import AudioToolbox
import CoreAudio
import Observation

/// The Mac's output moving without Kodama moving it: macOS moving on from a speaker that left,
/// or someone picking an output in the Sound menu.
struct OutputMove {
    /// The output the Mac plays to now, Kodama's own included.
    var to: AudioDevice
    /// Whether the output it played to before is gone: unplugged, switched off or out of range.
    var departed = false
    /// Whether the output it plays to now just connected, as AirPods that take over do.
    var arrived = false
}

extension OutputMove {
    /// How long after a speaker connects a move to it counts as macOS switching to it by
    /// itself rather than your pick.
    static let arrivalWindow: Duration = .seconds(10)

    /// The Mac's output moving from `oldID` to `output`. The old output departed if it isn't
    /// among the `connected` IDs any more; the new one arrived if it connected at
    /// `connectedAt`, less than ``arrivalWindow`` before `now`.
    init(from oldID: AudioObjectID?, to output: AudioDevice, connected: Set<AudioObjectID>, connectedAt: ContinuousClock.Instant?, now: ContinuousClock.Instant = .now) {
        to = output
        departed = oldID.map { !connected.contains($0) } ?? false
        arrived = connectedAt.map { now - $0 < Self.arrivalWindow } ?? false
    }
}

/// The Mac's outputs as Core Audio reports them, which one the Mac plays to, and each one's
/// volume and mute: its own, or Kodama's for a speaker that has none.
@MainActor
@Observable
final class Devices {
    private(set) var outputs: [AudioDevice]
    private(set) var defaultOutputID: AudioObjectID?
    /// Kodama's own entry in the Sound output list, while its driver is installed.
    private(set) var kodamaOutput: AudioDevice?
    /// Each output's own volume and mute, where it has them, so the sliders follow the volume
    /// keys and Control Center. Kept current by listeners: always for the Mac's output and
    /// the ticked speakers, and for every output while the menu shows them.
    private(set) var hardwareVolumes: [AudioObjectID: Float] = [:]
    private(set) var hardwareMutes: [AudioObjectID: Bool] = [:]

    private let store: SettingsStore
    /// Fixed sample outputs, whose IDs mean nothing to Core Audio.
    private let isPreview: Bool
    /// Told when Kodama's volume for a speaker changes what the engines play.
    @ObservationIgnored var changed: (AudioChange) -> Void = { _ in }
    @ObservationIgnored private var reportedLatencies: [AudioObjectID: Double] = [:]
    /// When each output Kodama saw connect while running did so.
    @ObservationIgnored private var connectedAt: [AudioObjectID: ContinuousClock.Instant] = [:]
    /// When Kodama last set each speaker's volume. A Bluetooth speaker reports a fast drag back
    /// late, as much as 0.6 s behind and in its own steps, so for a while after a write its
    /// readings are echoes, not news.
    @ObservationIgnored private var volumeWrites: [AudioObjectID: ContinuousClock.Instant] = [:]
    static let volumeSettleTime: Duration = .milliseconds(1500)
    /// Each output whose volume and mute Kodama follows.
    @ObservationIgnored private let levelListeners = AudioListeners(
        [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute].map {
            AudioObjectID.address($0, scope: kAudioObjectPropertyScopeOutput)
        })
    /// Whether to follow every output's level, ticked or not.
    @ObservationIgnored private var watchesEveryLevel = false
    /// A speaker's level to read again once it stops echoing Kodama's last change.
    @ObservationIgnored private var settledReads: [AudioObjectID: Task<Void, Never>] = [:]
    @ObservationIgnored private let releases = Releases()
    @ObservationIgnored private var outputLevelChanged: () -> Void = {}

    init(store: SettingsStore) {
        self.store = store
        isPreview = false
        outputs = Self.readOutputs()
        kodamaOutput = KodamaOutput.device()
        defaultOutputID = AudioDevice.defaultOutputID
        levelListeners.changed = { [weak self] in self?.levelChanged(on: $0) }
        listenToLevels()
    }

    /// Fixed outputs for previews and tests, at 60% where they have a volume of their own.
    init(preview outputs: [AudioDevice], kodamaOutput: AudioDevice?, defaultOutputID: AudioObjectID?, store: SettingsStore) {
        self.store = store
        isPreview = true
        self.outputs = outputs
        self.kodamaOutput = kodamaOutput
        self.defaultOutputID = defaultOutputID
        hardwareVolumes = Dictionary(uniqueKeysWithValues: outputs.filter(\.hasOwnVolume).map { ($0.id, Float(0.6)) })
        hardwareMutes = Dictionary(uniqueKeysWithValues: outputs.filter(\.hasOwnMute).map { ($0.id, false) })
    }

    /// Calls `devicesChanged` when outputs come and go or the Mac's output moves, and
    /// `outputLevelChanged` when the Mac output's volume or mute changes.
    func listen(devicesChanged: @escaping () -> Void, outputLevelChanged: @escaping () -> Void) {
        self.outputLevelChanged = outputLevelChanged
        let block: AudioObjectPropertyListenerBlock = { _, _ in
            MainActor.assumeIsolated {
                devicesChanged()
            }
        }
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
            var address = AudioObjectID.address(selector)
            AudioObjectAddPropertyListenerBlock(.system, &address, .main, block)
        }
    }

    // MARK: - The list

    /// Outputs Kodama lists and can send apps to: everything connected, minus the ones you hid.
    var listedOutputs: [AudioDevice] {
        outputs.filter { !isHidden($0) }
    }

    /// Speakers whose spirits visit when they connect. The Mac's AirPlay output comes and goes
    /// with what you pick in Control Center.
    var visitors: [AudioDevice] {
        listedOutputs.filter { $0.transport != .airPlay }
    }

    /// Connected outputs you hid.
    var hiddenOutputs: [AudioDevice] {
        outputs.filter(isHidden)
    }

    private func isHidden(_ output: AudioDevice) -> Bool {
        store.settings.hiddenOutputs.contains(output.uid)
    }

    /// Takes a speaker out of the menu and app routes, and back to full volume
    /// where Kodama sets it, since there's no slider left to set it with.
    func hide(_ output: AudioDevice) {
        var settings = store.settings
        settings.hiddenOutputs.insert(output.uid)
        settings.kodamaVolumes[output.uid] = nil
        settings.kodamaMutes.remove(output.uid)
        store.settings = settings
    }

    /// Lists a hidden speaker again, back in its app routes.
    func show(_ output: AudioDevice) {
        store.settings.hiddenOutputs.remove(output.uid)
    }

    /// Reads the outputs, Kodama's own output and the Mac's output again. Returns the outputs
    /// that connected if the outputs changed at all, and how the Mac's output moved if Kodama
    /// didn't move it.
    func refresh() -> (arrivals: [AudioDevice]?, move: OutputMove?) {
        let arrivals = refreshOutputs()
        guard let id = AudioDevice.defaultOutputID, id != defaultOutputID else {
            return (arrivals, nil)
        }
        let oldID = defaultOutputID
        defaultOutputID = id
        listenToLevels()
        guard let current = defaultOutput else {
            return (arrivals, nil)
        }
        return (arrivals, OutputMove(from: oldID, to: current, connected: AudioDevice.aliveIDs(), connectedAt: connectedAt[id]))
    }

    /// The outputs that are there to play to, leaving out any that Core Audio still lists after
    /// they stopped being alive.
    private static func readOutputs() -> [AudioDevice] {
        AudioDevice.all().filter { $0.isOutput && $0.isAlive }
    }

    private func refreshOutputs() -> [AudioDevice]? {
        let current = Self.readOutputs()
        let kodama = KodamaOutput.device()
        let kodamaOutputChanged = kodama != kodamaOutput
        var arrivals: [AudioDevice]?
        if kodamaOutputChanged {
            kodamaOutput = kodama
        }
        if current != outputs {
            let now = ContinuousClock.now
            let ids = Set(current.map(\.id))
            connectedAt = connectedAt.filter { ids.contains($0.key) }
            let connected = current.filter { output in !outputs.contains { $0.id == output.id } }
            for output in connected {
                connectedAt[output.id] = now
            }
            arrivals = connected
            outputs = current
            reportedLatencies = [:]
        }
        if kodamaOutputChanged || arrivals != nil {
            listenToLevels()
        }
        return arrivals
    }

    /// The latency an output reports for itself, read once per connection.
    func reportedLatency(of output: AudioDevice) -> Double {
        guard !isPreview else {
            return 0
        }
        if let latency = reportedLatencies[output.id] {
            return latency
        }
        let latency = DeviceDetails(device: output).reportedLatency ?? 0
        reportedLatencies[output.id] = latency
        return latency
    }

    /// The Mac's own speakers, or headphones plugged into it.
    var ownSpeakers: AudioDevice? {
        outputs.first { $0.transport == .builtIn }
    }

    // MARK: - The Mac's output

    /// The device the Mac plays to, Kodama's own output included.
    var defaultOutput: AudioDevice? {
        guard let defaultOutputID else {
            return nil
        }
        return kodamaOutput?.id == defaultOutputID ? kodamaOutput : outputs.first { $0.id == defaultOutputID }
    }

    /// Switches the Mac to `output` on Kodama's own account, noting it so the switch doesn't
    /// come back as someone else's pick.
    func makeDefault(_ output: AudioDevice) throws {
        guard !isPreview else {
            defaultOutputID = output.id
            return
        }
        try output.makeDefaultOutput()
        defaultOutputID = output.id
        listenToLevels()
    }

    /// Follows every output's level while `watchesAll` is true, as while the menu shows
    /// them.
    func setWatchesEveryLevel(_ watchesAll: Bool) {
        watchesEveryLevel = watchesAll
        listenToLevels()
    }

    /// Moves the level listeners to the outputs Kodama follows now: the Mac output, which the
    /// volume keys move, the ticked speakers, whose volumes their setup remembers, and every
    /// other output while ``setWatchesEveryLevel(_:)`` asks.
    func listenToLevels() {
        if !isPreview {
            levelListeners.listen(to: followedOutputs)
        }
    }

    var followedOutputs: Set<AudioObjectID> {
        let followed = watchesEveryLevel ? everyOutput : outputs.filter { store.settings.ticks.contains($0.uid) }
        return Set(followed.map(\.id) + [defaultOutputID].compactMap(\.self))
    }

    /// The outputs listed, plus Kodama's own.
    private var everyOutput: [AudioDevice] {
        outputs + [kodamaOutput].compactMap(\.self)
    }

    private func levelChanged(on device: AudioObjectID) {
        guard device != defaultOutputID else {
            outputLevelChanged()
            return
        }
        guard let output = everyOutput.first(where: { $0.id == device }) else {
            return
        }
        guard let written = volumeWrites[device], isSettling(device) else {
            note(volume: output.hardwareVolume, muted: output.hardwareMute, of: device)
            return
        }
        note(volume: nil, muted: output.hardwareMute, of: device)
        settledReads[device]?.cancel()
        settledReads[device] = Task { [weak self] in
            try? await Task.sleep(until: written + Self.volumeSettleTime, clock: .continuous)
            guard let self, !Task.isCancelled else {
                return
            }
            settledReads[device] = nil
            levelChanged(on: device)
        }
    }

    // MARK: - Volume and mute

    /// The output's own volume, or Kodama's for one without. Nil while its own isn't read yet.
    func volume(of output: AudioDevice) -> Float? {
        output.hasOwnVolume ? hardwareVolumes[output.id] : store.settings.kodamaVolumes[output.uid] ?? 1
    }

    func isMuted(_ output: AudioDevice) -> Bool {
        output.hasOwnMute ? hardwareMutes[output.id] == true : store.settings.kodamaMutes.contains(output.uid)
    }

    /// The gain Kodama plays each speaker it turns up or down itself at, by UID. The others
    /// play at full level and their own volume does the rest.
    var kodamaGains: [String: Float] {
        store.settings.kodamaVolumes.reduce(into: [:]) { gains, entry in
            gains[entry.key] = store.settings.kodamaMutes.contains(entry.key) ? 0 : entry.value
        }
    }

    func writeVolume(_ volume: Float, to output: AudioDevice) {
        guard output.hasOwnVolume else {
            if volume != self.volume(of: output) {
                setKodamaLevel(of: output) { $0.kodamaVolumes[output.uid] = volume }
            }
            return
        }
        hardwareVolumes[output.id] = volume
        guard !isPreview else {
            return
        }
        output.setHardwareVolume(volume)
        volumeWrites[output.id] = .now
    }

    func writeMute(_ muted: Bool, to output: AudioDevice) {
        guard output.hasOwnMute else {
            guard muted != isMuted(output) else {
                return
            }
            setKodamaLevel(of: output) { settings in
                if muted {
                    settings.kodamaMutes.insert(output.uid)
                } else {
                    settings.kodamaMutes.remove(output.uid)
                }
            }
            return
        }
        hardwareMutes[output.id] = muted
        if !isPreview {
            output.setHardwareMute(muted)
        }
    }

    /// Changes Kodama's own level for a speaker. The first change starts Kodama capturing for it.
    private func setKodamaLevel(of output: AudioDevice, _ change: (inout KodamaSettings) -> Void) {
        let uid = output.uid
        var settings = store.settings
        let isNew = settings.kodamaVolumes[uid] == nil
        settings.kodamaVolumes[uid] = settings.kodamaVolumes[uid] ?? 1
        change(&settings)
        store.settings = settings
        changed(isNew ? .engines : .mix)
        releases.schedule(uid) { [weak self] in
            self?.needsNothing(uid) ?? false
        } release: { [weak self] in
            self?.store.settings.kodamaVolumes[uid] = nil
            self?.changed(.engines)
        }
    }

    private func needsNothing(_ uid: String) -> Bool {
        KodamaSettings.isFullVolume(store.settings.kodamaVolumes[uid] ?? 1) && !store.settings.kodamaMutes.contains(uid)
    }

    /// An output's own volume and mute as Core Audio has them now, or as last set in previews.
    func readLevel(of output: AudioDevice) -> (volume: Float?, muted: Bool?) {
        isPreview ? (hardwareVolumes[output.id], hardwareMutes[output.id]) : (output.hardwareVolume, output.hardwareMute)
    }

    /// Takes a reading of an output's level without writing anything back.
    func note(volume: Float?, muted: Bool?, of output: AudioObjectID) {
        if let muted, hardwareMutes[output] != muted {
            hardwareMutes[output] = muted
        }
        if let volume, hardwareVolumes[output] != volume {
            hardwareVolumes[output] = volume
        }
    }

    /// Whether a speaker may still be echoing Kodama's last volume change back.
    func isSettling(_ id: AudioObjectID) -> Bool {
        volumeWrites[id].map { ContinuousClock.now - $0 < Self.volumeSettleTime } ?? false
    }

    func refreshHardwareLevels() {
        var volumes: [AudioObjectID: Float] = [:]
        var mutes: [AudioObjectID: Bool] = [:]
        for output in everyOutput {
            // Mid-drag a speaker still reports where the slider was a moment ago.
            volumes[output.id] = isSettling(output.id) ? hardwareVolumes[output.id] : output.hardwareVolume
            mutes[output.id] = output.hardwareMute
        }
        if volumes != hardwareVolumes {
            hardwareVolumes = volumes
        }
        if mutes != hardwareMutes {
            hardwareMutes = mutes
        }
    }
}
