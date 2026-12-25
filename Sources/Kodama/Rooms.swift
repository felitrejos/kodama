import CoreAudio
import KodamaCore
import Observation

/// Speakers that couldn't start playing together, by the IDs they had, which a speaker that
/// reconnects doesn't keep.
private struct Hold {
    let outputs: Set<AudioObjectID>
    let reason: String
}

/// A speaker you ticked that isn't connected.
struct AwaySpeaker: Identifiable, Equatable {
    let uid: String
    let name: String
    /// What macOS called it when Kodama last saw it.
    let macName: String

    var id: String {
        uid
    }
}

/// The speakers you ticked, which play together in sync once there are two, and how they
/// line up and balance.
@MainActor
@Observable
final class Rooms {
    /// Told when a change needs the engines to catch up.
    @ObservationIgnored var changed: (AudioChange) -> Void = { _ in }
    /// Speakers that couldn't start playing together, and why. Their lead plays alone while
    /// those same connections are here, until you change the ticks.
    private var hold: Hold?
    /// When the speakers connected now all were.
    @ObservationIgnored private var connectedSince = ContinuousClock.now
    /// Whether they brought a remembered setup back when they connected, until macOS switches
    /// to one of them by itself, as it does once.
    @ObservationIgnored private var broughtSetupBack = false
    /// How much later the sync check plays speakers for now, by UID, on top of what's saved.
    private var following: [String: Double] = [:]
    /// How much later speakers that are still settling play, by UID, on top of that.
    private var leads: [String: Double] = [:]
    private let store: SettingsStore
    private let devices: Devices
    private let problems: Problems
    private let volumeKeys: VolumeKeys

    init(store: SettingsStore, devices: Devices, problems: Problems) {
        self.store = store
        self.devices = devices
        self.problems = problems
        volumeKeys = VolumeKeys(devices: devices)
    }

    /// Picks up where Kodama left off. In another setup than last time, the speakers that
    /// play there come back; in the same one, a speaker you picked while Kodama was closed
    /// plays alone.
    /// - Parameter soundRestarted: Kodama just restarted Core Audio, so the Mac's output is
    ///   where macOS went meanwhile rather than your pick.
    func startUp(soundRestarted: Bool = false) {
        dropEndedAirPlay()
        if followSetup() {
            return
        }
        if !soundRestarted, let current = devices.defaultOutput, devices.listedOutputs.contains(current), !isTicked(current), !aTickIsAway {
            store.settings.ticks = [current.uid]
        }
        if store.settings.ticks.isEmpty {
            store.settings.ticks = firstTicks
        }
        rememberNames()
        playWhereTicked()
    }

    /// The speakers you last played together, else the Mac's own.
    private var firstTicks: Set<String> {
        if !store.settings.lastTogether.isEmpty {
            return store.settings.lastTogether
        }
        return Set([fallbackOutput?.uid].compactMap(\.self))
    }

    /// A ticked speaker isn't connected, so an output you didn't tick may be where macOS went
    /// without it rather than your pick.
    private var aTickIsAway: Bool {
        !store.settings.ticks.isSubset(of: devices.outputs.map(\.uid))
    }

    /// Where the Mac plays when Kodama has nowhere better: its own speakers, else the first
    /// speaker listed.
    private var fallbackOutput: AudioDevice? {
        devices.listedOutputs.first { $0.transport == .builtIn } ?? devices.listedOutputs.first
    }

    private var playsToKodamaOutput: Bool {
        devices.kodamaOutput.map { $0.id == devices.defaultOutputID } ?? false
    }

    // MARK: - State for the menu

    /// Two or more ticks that count, which play together in sync unless they couldn't start.
    var playsTogether: Bool {
        countedTicks.count > 1 && !isHeld
    }

    /// The ticks that count now: on speakers that are here, or away under a name the menu can
    /// list. A hidden speaker's tick waits until you show it again, and one Kodama never saw
    /// waits until it connects.
    private var countedTicks: Set<String> {
        Set(activeOutputs.map(\.uid)).union(awaySpeakers.map(\.uid))
    }

    private var isHeld: Bool {
        hold.map { $0.outputs == Set(activeOutputs.map(\.id)) } ?? false
    }

    /// Why the speakers couldn't start playing together, for their lead's row while it plays
    /// alone.
    func holdReason(for output: AudioDevice) -> String? {
        isHeld && output == leadSpeaker ? hold?.reason : nil
    }

    /// Ticked, but silent while its speakers are held to their lead.
    func isWaiting(_ output: AudioDevice) -> Bool {
        isHeld && isTicked(output) && output != leadSpeaker
    }

    /// The ticked speakers that are connected right now, in the order Core Audio lists them.
    var activeOutputs: [AudioDevice] {
        devices.listedOutputs.filter(isTicked)
    }

    /// The Mac's own speakers, or headphones plugged into it while those are what plays.
    var ownSpeakers: AudioDevice? {
        (activeOutputs + devices.outputs).first { $0.transport == .builtIn }
    }

    /// The speakers playing in sync, or nil while one speaker plays on its own.
    var outputsInSync: [AudioDevice]? {
        let active = activeOutputs
        return playsTogether && !active.isEmpty ? active : nil
    }

    /// The speakers you ticked that aren't connected, except those you hid.
    var awaySpeakers: [AwaySpeaker] {
        named(store.settings.ticks.subtracting(store.settings.hiddenOutputs))
    }

    /// Every speaker Kodama knows from a setup or a tick that isn't connected.
    var absentSpeakers: [AwaySpeaker] {
        named(Set(store.settings.speakerNames.keys))
    }

    private func named(_ uids: Set<String>) -> [AwaySpeaker] {
        uids.subtracting(connected)
            .compactMap { uid in store.settings.speakerNames[uid].map { AwaySpeaker(uid: uid, name: store.settings.name(of: uid, onMac: $0), macName: $0) } }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func isTicked(_ output: AudioDevice) -> Bool {
        store.settings.ticks.contains(output.uid)
    }

    /// Whether the speakers playing together go by what they report, rather than by what the
    /// microphone heard.
    var needsCalibration: Bool {
        guard activeOutputs.count > 1, let leadSpeaker else {
            return false
        }
        return alignment?.isAligned(ledBy: leadSpeaker.uid) != true
    }

    /// Whether a microphone in the room could hear every speaker playing.
    var canAllBeHeard: Bool {
        !activeOutputs.contains { $0.isWorn || isMuted($0) }
    }

    /// Everything you hear is muted: every speaker playing together, or the Mac's output.
    var isSoundMuted: Bool {
        if let outputsInSync {
            return outputsInSync.allSatisfy(isMuted)
        }
        let output = devices.outputs.first { $0.id == devices.defaultOutputID }
        return output.map(isMuted) == true
    }

    /// The speaker the others follow: its clock drives theirs. Kodama picks the wireless
    /// speaker with the most delay, usually the one the rest already wait for, because a
    /// Bluetooth link is the part most likely to crackle when its audio is resampled; wired
    /// speakers take resampling in stride. Align then lines the rest up with it.
    var leadSpeaker: AudioDevice? {
        lead(of: activeOutputs)
    }

    /// The speaker that would lead if `active` played together.
    func lead(of active: [AudioDevice]) -> AudioDevice? {
        let wireless = active.filter(\.isWireless)
        if let slowest = wireless.max(by: { devices.reportedLatency(of: $0) < devices.reportedLatency(of: $1) }) {
            return slowest
        }
        return active.first { $0.transport == .builtIn } ?? active.first
    }

    /// How long the slowest of the speakers playing says it takes, in seconds.
    var slowestLatency: Double {
        activeOutputs.map { devices.reportedLatency(of: $0) }.max() ?? 0
    }

    /// The speakers playing together, whose alignment results apply now.
    var playingSet: Set<String> {
        Set(activeOutputs.map(\.uid))
    }

    /// The alignment results for the speakers playing together, if you aligned them.
    var alignment: SpeakerSet? {
        let speakers = playingSet
        return store.settings.alignments.first { $0.speakers == speakers }
    }

    /// The alignment's measurements, if they were taken with today's lead.
    private var measurements: [String: Measurement] {
        guard let alignment, alignment.measuredLeadUID == leadSpeaker?.uid else {
            return [:]
        }
        return alignment.measurements
    }

    /// How the wireless speakers playing settle after they start, if they've been heard doing it.
    var settlingCurves: [String: SettlingCurve] {
        guard let alignment, alignment.settlingLeadUID == leadSpeaker?.uid else {
            return [:]
        }
        return alignment.settling
    }

    /// How long each playing speaker waits so they sound as one.
    var delays: [String: Double] {
        // One that wasn't measured counts as the slowest, so nobody waits for it.
        let measurements = measurements
        let slowest = measurements.values.map(\.latency).max() ?? 0
        let latencies = playingSet.reduce(into: [:]) { $0[$1] = measurements[$1]?.latency ?? slowest }
        let drifts = (alignment?.drifts ?? [:]).merging(following) { $0 + $1 }
        var delays = AlignmentPlan.delays(latencies: latencies, corrections: drifts)
        delays.merge(leads.filter { delays.keys.contains($0.key) }) { $0 + $1 }
        // Corrections add up, and nobody has to wait for the wait they share.
        let shared = delays.values.min() ?? 0
        return delays.mapValues { $0 - shared }
    }

    func measurement(for output: AudioDevice) -> Measurement? {
        measurements[output.uid]
    }

    func delay(for output: AudioDevice) -> Double? {
        delays[output.uid]
    }

    /// The slider value for a speaker row: the speaker's own volume, like Control Center,
    /// so it's never a second volume stacked on one you can't see. Only a speaker without a
    /// volume of its own uses Kodama's. Nil when the row has no slider, as for a speaker that
    /// isn't ticked or is waiting. The output the Mac plays to while no ticked speaker is
    /// listed has one too, since that's what you hear. Zero while muted, the left end of the
    /// slider.
    func volume(for output: AudioDevice) -> Float? {
        let isHeard = isTicked(output) && !isWaiting(output) || activeOutputs.isEmpty && output.id == devices.defaultOutputID
        guard isHeard else {
            return nil
        }
        return devices.volume(of: output).map { isMuted(output) ? 0 : $0 }
    }

    /// Muted, or turned all the way down, as the volume keys can: the left end of the
    /// slider is mute.
    func isMuted(_ output: AudioDevice) -> Bool {
        devices.isMuted(output) || devices.volume(of: output) == 0
    }

    /// The level unmuting a speaker that was turned all the way down brings it back to.
    static let unmutedFromSilence: Float = 0.25

    // MARK: - Speakers

    /// Ticks a speaker or takes its tick off, as ``canUntick(_:)`` allows. While no ticked
    /// speaker is listed, the speaker you click plays alone.
    func toggle(_ output: AudioDevice) {
        if isTicked(output) {
            untick(output.uid)
        } else if activeOutputs.isEmpty {
            playOnly(output)
        } else {
            setTicks(store.settings.ticks.union([output.uid]))
        }
    }

    /// Takes the tick off the speaker with `uid`, as ``canUntick(_:)`` allows.
    func untick(_ uid: String) {
        if canUntick(uid) {
            setTicks(store.settings.ticks.subtracting([uid]))
        }
    }

    /// Whether the tick on the speaker with `uid` can come off: another tick that counts has to
    /// stay, on a speaker that's here unless none is, so something always plays.
    func canUntick(_ uid: String) -> Bool {
        let rest = countedTicks.subtracting([uid])
        return !rest.isEmpty && (activeOutputs.isEmpty || activeOutputs.contains { rest.contains($0.uid) })
    }

    /// Plays through this speaker alone.
    func playOnly(_ output: AudioDevice) {
        setTicks([output.uid])
    }

    /// The speakers playing couldn't start together: their lead plays alone and says why,
    /// keeping the ticks for another try.
    func holdToLead(because message: String) {
        hold = Hold(outputs: Set(activeOutputs.map(\.id)), reason: message)
        playWhereTicked()
        rememberBalance()
    }

    /// Takes a speaker out of the menu and app routes, keeping its tick for when you show it
    /// again. If the Mac played to it with no other ticked speaker listed, the Mac's own
    /// speakers take over.
    func hide(_ output: AudioDevice) {
        devices.hide(output)
        if output.id == devices.defaultOutputID, activeOutputs.isEmpty, let fallbackOutput {
            makeDefault(fallbackOutput)
        }
        followTicks()
    }

    /// Lists a hidden speaker again, playing again if it's ticked.
    func show(_ output: AudioDevice) {
        devices.show(output)
        followTicks()
    }

    /// Forgets a speaker that isn't connected: its place in every setup, its alignments and
    /// the apps sent to it. It starts over if it ever comes back.
    func forget(_ uid: String) {
        guard !connected.contains(uid) else {
            return
        }
        drop([uid])
        tickSomething()
        followTicks()
    }

    private func drop(_ uids: Set<String>) {
        guard !uids.isEmpty else {
            return
        }
        var settings = store.settings
        settings.ticks.subtract(uids)
        settings.lastTogether.subtract(uids)
        settings.setups = settings.setups.compactMap { setup in
            let ticks = setup.ticks.subtracting(uids)
            guard setup.connected.isDisjoint(with: uids), !ticks.isEmpty else {
                return nil
            }
            return Setup(connected: setup.connected, ticks: ticks, volumes: setup.volumes)
        }
        settings.alignments.removeAll { !$0.speakers.isDisjoint(with: uids) }
        settings.appRoutes = settings.appRoutes.filter { !uids.contains($0.value) }
        settings.kodamaVolumes = settings.kodamaVolumes.filter { !uids.contains($0.key) }
        settings.kodamaMutes.subtract(uids)
        settings.hiddenOutputs.subtract(uids)
        settings.speakerNames = settings.speakerNames.filter { !uids.contains($0.key) }
        settings.looks = settings.looks.filter { !uids.contains($0.key) }
        store.settings = settings
    }

    /// With no tick left, ticks where the Mac plays.
    private func tickSomething() {
        let current = devices.listedOutputs.first { $0.id == devices.defaultOutputID }
        if store.settings.ticks.isEmpty, let output = current ?? fallbackOutput {
            store.settings.ticks = [output.uid]
        }
    }

    /// macOS calls every AirPlay speaker you pick in Control Center "AirPlay" and gives it a
    /// new UID each time, so one that left never comes back.
    private func dropEndedAirPlay() {
        drop(Set(store.settings.speakerNames.filter { $0.value == "AirPlay" }.keys).subtracting(connected))
    }

    // MARK: - Setups

    /// How long the same speakers have to stay connected to count as a setup rather than
    /// others still on their way in or out.
    private static let setupSettleTime: Duration = .seconds(10)
    private static let maximumSetups = 40

    private var connected: Set<String> {
        Set(devices.outputs.map(\.uid))
    }

    /// Keeps who plays now, and how loud, for when the same speakers are connected again.
    func rememberSetup() {
        guard !store.settings.ticks.isEmpty, !connected.isEmpty,
            !devices.outputs.contains(where: { $0.transport == .airPlay }) else {
            return
        }
        let volumes = activeOutputs.compactMap { output in devices.volume(of: output).map { (output.uid, $0) } }
        let setup = Setup(connected: connected, ticks: store.settings.ticks, volumes: Dictionary(uniqueKeysWithValues: volumes))
        guard setup != store.settings.setups.last else {
            return
        }
        var setups = store.settings.setups.filter { $0.connected != setup.connected }
        setups.append(setup)
        store.settings.setups = setups.suffix(Self.maximumSetups)
    }

    /// Called before Kodama reads the speakers again: keeps the setup that may be ending.
    func outputsWillChange(now: ContinuousClock.Instant = .now) {
        if now - connectedSince >= Self.setupSettleTime {
            rememberSetup()
        }
    }

    /// If other speakers are connected than before, those that played with them last time
    /// play again, as loud as they were. Returns whether they did.
    @discardableResult
    func followSetup() -> Bool {
        guard connected != store.settings.lastConnected else {
            return false
        }
        connectedSince = .now
        store.settings.lastConnected = connected
        broughtSetupBack = false
        guard let setup = store.settings.setups.last(where: { $0.connected == connected }) else {
            return false
        }
        problems.clear()
        store.settings.ticks = setup.ticks
        if countedTicks.count > 1 {
            store.settings.lastTogether = setup.ticks
        }
        rememberNames()
        endLapsedHold()
        for output in activeOutputs {
            if let volume = setup.volumes[output.uid], volume != devices.volume(of: output) {
                devices.writeVolume(volume, to: output)
            }
        }
        playWhereTicked()
        if let output = devices.defaultOutput, setup.volumes[output.uid] != nil {
            volumeKeys.moved(output) { [weak self] in self?.activeOutputs ?? [] }
        }
        devices.listenToLevels()
        broughtSetupBack = true
        return true
    }

    private func setTicks(_ ticks: Set<String>) {
        if hold != nil {
            hold = nil
        }
        problems.clear()
        store.settings.ticks = ticks
        rememberNames()
        if countedTicks.count > 1 {
            store.settings.lastTogether = ticks
        }
        followTicks()
        rememberSetup()
    }

    private func followTicks() {
        endLapsedHold()
        playWhereTicked()
        devices.listenToLevels()
        changed(.engines)
        rememberBalance()
    }

    /// Ends the hold once the speakers it held change, so those playing now try together
    /// again. Returns whether it ended.
    @discardableResult
    private func endLapsedHold() -> Bool {
        guard hold != nil, !isHeld else {
            return false
        }
        hold = nil
        return true
    }

    /// Outputs came or went, `arrivals` among them. A ticked speaker that connected plays
    /// again, speakers that couldn't start together try again once they change, and the Mac
    /// leaves Kodama's output once no ticked speaker is left to play.
    func followOutputs(arrivals: [AudioDevice]) {
        dropEndedAirPlay()
        tickSomething()
        rememberNames()
        let holdEnded = endLapsedHold()
        if holdEnded || arrivals.contains(where: isTicked) || playsToKodamaOutput {
            playWhereTicked()
        }
    }

    /// Keeps the names of the ticked speakers that are here, in this setup and the others, of
    /// those you last played together and of those apps are sent to, for when they're away.
    private func rememberNames() {
        let settings = store.settings
        let kept = settings.setups.reduce(settings.ticks.union(settings.lastTogether).union(settings.appRoutes.values)) { $0.union($1.ticks) }
        var names = settings.speakerNames.filter { kept.contains($0.key) }
        for output in devices.outputs where kept.contains(output.uid) {
            names[output.uid] = output.name
        }
        if names != settings.speakerNames {
            store.settings.speakerNames = names
        }
    }

    private func playWhereTicked() {
        if let wantedDefault, wantedDefault.id != devices.defaultOutputID {
            makeDefault(wantedDefault)
        }
    }

    /// Where the Mac should play: Kodama's output while speakers play together, or else their
    /// lead, so the volume keys reach them. One speaker is its own lead. While no ticked
    /// speaker is listed the Mac stays where macOS put it, unless that's Kodama's output, which
    /// would play nothing.
    private var wantedDefault: AudioDevice? {
        guard !activeOutputs.isEmpty else {
            return playsToKodamaOutput ? fallbackOutput : nil
        }
        if playsTogether, let kodamaOutput = devices.kodamaOutput {
            return kodamaOutput
        }
        return leadSpeaker
    }

    /// All the way down mutes the speaker, at the level a drag or swipe started from, so
    /// unmuting brings it back.
    func setVolume(_ volume: Float, for output: AudioDevice, gestureStart: Float? = nil) {
        guard volume > 0 else {
            if !devices.isMuted(output) {
                volumeKeys.setMute(true, for: output)
            }
            if let gestureStart, gestureStart > 0, devices.volume(of: output) != gestureStart {
                write(gestureStart, to: output)
            }
            return
        }
        // Reaching for the slider means you want to hear it.
        if devices.isMuted(output) {
            volumeKeys.setMute(false, for: output)
        } else if devices.volume(of: output) == volume {
            return
        }
        write(volume, to: output)
    }

    private func write(_ volume: Float, to output: AudioDevice) {
        devices.writeVolume(volume, to: output)
        volumeKeys.moved(output) { [weak self] in self?.activeOutputs ?? [] }
    }

    /// Moves a speaker's slider by a step, as the arrow keys and VoiceOver do.
    func changeVolume(of output: AudioDevice, by step: Float) {
        guard let volume = volume(for: output) else {
            return
        }
        setVolume(min(max(volume + step, 0), 1), for: output)
    }

    func toggleMute(_ output: AudioDevice) {
        if devices.volume(of: output) == 0 {
            setVolume(Self.unmutedFromSilence, for: output)
        } else {
            volumeKeys.setMute(!devices.isMuted(output), for: output)
        }
    }

    // MARK: - Alignment

    /// Keeps what the opening measured for the speakers it heard, unless you already aligned
    /// them, and plays through them if `playing`. Without its lead, `leadUID`, a set can't be
    /// lined up from these measurements.
    func keepOpening(_ outcome: CalibrationOutcome, leadUID: String, playing: Bool) {
        let heard = Set(outcome.measurements.keys)
        guard heard.count > 1 else {
            return
        }
        let isAligned = store.settings.alignments.contains { $0.speakers == heard && $0.isAligned(ledBy: leadUID) }
        if heard.contains(leadUID), !isAligned {
            record(outcome, leadUID: leadUID, for: heard)
        }
        if playing {
            setTicks(heard)
        }
    }

    /// Keeps an alignment's results for the speakers playing together, measured with
    /// `leadUID` as the clock.
    func recordCalibration(_ outcome: CalibrationOutcome, leadUID: String) {
        record(outcome, leadUID: leadUID, for: playingSet)
    }

    private func record(_ outcome: CalibrationOutcome, leadUID: String, for speakers: Set<String>) {
        updateAlignment(of: speakers) { alignment in
            // Measurements under another lead don't mix with these; start over.
            if alignment.measuredLeadUID != leadUID {
                alignment.measurements = [:]
            }
            alignment.measurements.merge(outcome.measurements) { $1 }
            alignment.measuredLeadUID = leadUID
            // A speaker without a steady answer goes back to the approximate alignment rather
            // than keeping an old number that may be just as wrong.
            for uid in outcome.unsteady + outcome.unheard {
                alignment.measurements[uid] = nil
            }
            // Fresh measurements start clean; old automatic corrections no longer apply.
            alignment.drifts = [:]
            alignment.listenedLeadUID = nil
            alignment.calibratedAt = .now
        }
        if speakers == playingSet {
            following = [:]
        }
        changed(.mix)
    }

    /// Plays speakers this much later, as far as the sync check can tell so far. It's only
    /// saved once they're heard in step, since a speaker that just started is still moving.
    func follow(_ corrections: [String: Double]) {
        following.merge(corrections) { $0 + $1 }
        changed(.mix)
    }

    /// Plays speakers later while they settle, by UID.
    func makeUp(for leads: [String: Double]) {
        guard leads != self.leads else {
            return
        }
        self.leads = leads
        changed(.mix)
    }

    /// Leaves speakers where they are, without making up for how they settle anymore.
    func stopMakingUp() {
        following.merge(leads) { $0 + $1 }
        leads = [:]
        changed(.mix)
    }

    /// Goes back to what's saved, for speakers that started over.
    func stopFollowing() {
        following = [:]
        leads = [:]
        changed(.mix)
    }

    /// Saves the delays that brought the speakers playing together in step, and how they
    /// settled.
    func keepInStep(settling: [String: SettlingCurve] = [:]) {
        let lead = leadSpeaker?.uid
        let speakers = playingSet
        updateAlignment(of: speakers) { alignment in
            // What another lead measured would come back on top if it led again.
            if alignment.measuredLeadUID != lead {
                alignment.measurements = [:]
            }
            alignment.drifts.merge(following) { $0 + $1 }
            let shared = speakers.map { alignment.drifts[$0, default: 0] }.min() ?? 0
            alignment.drifts = speakers.reduce(into: [:]) { $0[$1] = alignment.drifts[$1, default: 0] - shared }
            if !settling.isEmpty {
                alignment.settling = alignment.settlingLeadUID == lead ? alignment.settling.merging(settling) { $1 } : settling
                alignment.settlingLeadUID = lead
            }
            alignment.listenedLeadUID = lead
            alignment.calibratedAt = .now
        }
        following = [:]
    }

    private func updateAlignment(of speakers: Set<String>, _ update: (inout SpeakerSet) -> Void) {
        guard let index = store.settings.alignments.firstIndex(where: { $0.speakers == speakers }) else {
            var alignment = SpeakerSet(speakers: speakers)
            update(&alignment)
            store.settings.alignments.append(alignment)
            return
        }
        update(&store.settings.alignments[index])
    }

    // MARK: - Volume keys

    /// Told when you turn the sound up or down somewhere else than in Kodama.
    var volumeTurned: () -> Void {
        get { volumeKeys.turned }
        set { volumeKeys.turned = newValue }
    }

    /// How loud each speaker that's playing is.
    var levels: [Chorus.Level] {
        activeOutputs.filter { !isWaiting($0) }.compactMap { output in
            devices.volume(of: output).map { Chorus.Level(speaker: output, volume: Double($0), isMuted: isMuted(output)) }
        }
    }

    /// Notes the playing speakers' balance for the volume keys to keep.
    func rememberBalance() {
        volumeKeys.remember(activeOutputs)
    }

    /// Carries a change to the Mac output's level over to the speakers playing together.
    func followOutputLevel() {
        volumeKeys.follow(outputsInSync)
    }

    // MARK: - Kodama in the Sound list

    /// Follows a move of the Mac's output that Kodama didn't make. macOS moving on from a
    /// speaker that left keeps the ticks and the Mac playing where they say. So does macOS
    /// moving to a speaker that just connected, if it's ticked or its setup came back without
    /// it. Picking Kodama in the Sound menu brings back the speakers you last played together,
    /// and picking any other speaker plays it alone. The speaker the Mac moved to plays, so
    /// its problem is gone.
    func defaultOutputMoved(_ move: OutputMove) {
        problems.clear(about: .speaker(uid: move.to.uid))
        let isMacOSsPick = move.departed || (move.arrived && (broughtSetupBack || isTicked(move.to)))
        if move.arrived {
            broughtSetupBack = false
        }
        if isMacOSsPick {
            playWhereTicked()
        } else if move.to == devices.kodamaOutput {
            if playsTogether {
                playWhereTicked()
            } else {
                setTicks(store.settings.lastTogether.count > 1 ? store.settings.lastTogether : store.settings.ticks)
            }
        } else if devices.listedOutputs.contains(move.to), store.settings.ticks != [move.to.uid] {
            setTicks([move.to.uid])
        }
    }

    /// Hands the Mac back to a real speaker if it's playing to Kodama, so it isn't left silent:
    /// the lead of the speakers playing, else the built-in speakers.
    func leaveKodamaOutput() {
        guard playsToKodamaOutput else {
            return
        }
        if let target = leadSpeaker ?? fallbackOutput {
            makeDefault(target)
        }
    }

    /// Switches the Mac on Kodama's own account. A failure belongs to the speaker's row, unless
    /// it has none: Kodama's own output, or a hidden speaker. Success clears the row's problem.
    private func makeDefault(_ output: AudioDevice) {
        do {
            try devices.makeDefault(output)
            problems.clear(about: .speaker(uid: output.uid))
        } catch where devices.listedOutputs.contains(output) {
            problems.show("Couldn't play here.", about: .speaker(uid: output.uid))
        } catch {
            problems.show("Couldn't switch to \(store.settings.name(of: output)).", about: .general)
        }
    }
}
