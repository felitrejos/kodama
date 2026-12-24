import Foundation
import KodamaCore
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RoomsTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch
    private let airPods = PreviewData.airPods

    @Test func clickingASpeakerTicksItAndTwoTicksPlayTogether() {
        let model = PreviewData.model(ticks: ["speakers"])
        #expect(!model.rooms.playsTogether)
        model.rooms.toggle(klipsch)
        #expect(model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == klipsch.id, "Without Kodama in the Sound menu, the Mac plays through the lead")
        model.rooms.toggle(speakers)
        model.rooms.toggle(airPods)
        #expect(model.rooms.activeOutputs == [klipsch, airPods])
        model.rooms.toggle(klipsch)
        #expect(!model.rooms.playsTogether)
        #expect(model.rooms.activeOutputs == [airPods])
        #expect(model.devices.defaultOutputID == airPods.id)
    }

    @Test func theLastTickCannotComeOff() {
        let model = PreviewData.model(ticks: ["klipsch"])
        model.rooms.toggle(klipsch)
        #expect(model.rooms.isTicked(klipsch))
    }

    @Test func aTickOnASpeakerThatIsAwayOrHiddenDoesNotKeepTheLastOneOn() {
        for other in ["gone", PreviewData.display.uid] {
            let model = PreviewData.model(ticks: ["klipsch", other])
            model.rooms.toggle(klipsch)
            #expect(model.rooms.activeOutputs == [klipsch])
        }
    }

    @Test func playOnlyHereLeavesJustThatSpeaker() {
        let model = PreviewData.model()
        model.rooms.playOnly(airPods)
        #expect(model.rooms.activeOutputs == [airPods])
        #expect(!model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == airPods.id)
    }

    @Test func aHiddenSpeakersTickWaitsUntilYouShowIt() {
        let model = PreviewData.model(kodamaOutputStatus: .installed)
        var changes: [AudioChange] = []
        model.rooms.changed = { changes.append($0) }
        model.rooms.hide(klipsch)
        #expect(!model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == speakers.id)
        model.rooms.show(klipsch)
        #expect(model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == PreviewData.kodamaOutput.id)
        #expect(changes == [.engines, .engines])
    }

    @Test func theLastSetPlayedTogetherLeavesOutAHiddenSpeaker() throws {
        let model = PreviewData.model(ticks: ["speakers"], kodamaOutputStatus: .installed)
        model.rooms.toggle(klipsch)
        model.rooms.toggle(airPods)
        model.rooms.hide(klipsch)
        model.rooms.toggle(airPods)
        try macOSMoves(model, OutputMove(to: PreviewData.kodamaOutput))
        #expect(model.rooms.activeOutputs == [speakers, airPods])
        #expect(model.devices.defaultOutputID == PreviewData.kodamaOutput.id)
    }

    @Test func hidingTheOnlyTickedSpeakerPlaysTheMacsOwn() {
        let model = PreviewData.model(ticks: ["klipsch"])
        model.rooms.hide(klipsch)
        #expect(model.devices.defaultOutputID == speakers.id)
        #expect(model.rooms.volume(for: speakers) != nil)
    }

    @Test func aTickKodamaNeverSawWaitsUntilItConnects() {
        var settings = PreviewData.settings
        settings.ticks = ["speakers", "airpods"]
        settings.speakerNames = [:]
        let store = SettingsStore(preview: settings)
        let model = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], store: store, defaultOutputID: nil, kodamaOutputStatus: .installed)
        model.rooms.startUp()
        #expect(!model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == speakers.id)

        let connected = KodamaModel(previewOutputs: [speakers, klipsch, airPods], apps: [], store: store, defaultOutputID: speakers.id, kodamaOutputStatus: .installed)
        connected.rooms.followOutputs(arrivals: [airPods])
        #expect(connected.rooms.playsTogether)
        #expect(connected.devices.defaultOutputID == PreviewData.kodamaOutput.id)
    }

    // MARK: - What the opening measured

    private func measured(_ uids: String...) -> CalibrationOutcome {
        CalibrationOutcome(measurements: Dictionary(uniqueKeysWithValues: uids.map { ($0, Measurement(latency: 0.2, spread: 0)) }))
    }

    @Test func theOpeningLinesUpAndPlaysTheSpeakersItHeard() {
        let model = PreviewData.model(ticks: ["speakers"])
        model.store.settings.alignments = []
        model.rooms.keepOpening(measured("speakers", "klipsch"), leadUID: "klipsch", playing: true)
        #expect(model.rooms.activeOutputs == [speakers, klipsch])
        #expect(!model.rooms.needsCalibration)
    }

    @Test func theOpeningLeavesYourSpeakersAndAlignmentsAlone() {
        let model = PreviewData.model(ticks: ["speakers"])
        model.rooms.keepOpening(measured("speakers", "klipsch"), leadUID: "klipsch", playing: false)
        #expect(model.store.settings.ticks == ["speakers"])

        var better = measured("speakers", "klipsch")
        better.measurements["klipsch"]?.latency = 0.3
        model.rooms.keepOpening(better, leadUID: "klipsch", playing: false)
        #expect(model.store.settings.alignments.last?.measurements["klipsch"]?.latency == 0.2)

        var listened = SpeakerSet(speakers: ["speakers", "klipsch"])
        listened.listenedLeadUID = "klipsch"
        listened.drifts = ["speakers": 0.02]
        model.store.settings.alignments = [listened]
        model.rooms.keepOpening(better, leadUID: "klipsch", playing: false)
        #expect(model.store.settings.alignments == [listened], "Listening lined them up")
    }

    @Test func theOpeningAlignsNothingWithoutItsLead() {
        let model = PreviewData.model(ticks: ["speakers"])
        model.store.settings.alignments = []
        model.rooms.keepOpening(measured("speakers", "display"), leadUID: "klipsch", playing: true)
        #expect(model.store.settings.alignments.isEmpty)
        #expect(model.store.settings.ticks == ["speakers", "display"])
    }

    // MARK: - Following macOS

    /// macOS moving the Mac's output by itself, or for a pick in the Sound menu.
    private func macOSMoves(_ model: KodamaModel, _ move: OutputMove) throws {
        try model.devices.makeDefault(move.to)
        model.rooms.defaultOutputMoved(move)
    }

    @Test func aSpeakersProblemGoesOnceItPlays() throws {
        let model = PreviewData.model(ticks: ["klipsch"])
        try model.devices.makeDefault(speakers)
        model.problems.show("Couldn't play here.", about: .speaker(uid: klipsch.uid))
        model.rooms.followOutputs(arrivals: [klipsch])
        #expect(model.devices.defaultOutputID == klipsch.id)
        #expect(model.problems.current == nil)

        model.problems.show("Couldn't play here.", about: .speaker(uid: airPods.uid))
        try macOSMoves(model, OutputMove(to: klipsch, departed: true))
        #expect(model.problems.problem(about: .speaker(uid: airPods.uid)) != nil, "Another speaker playing doesn't fix it")

        let arriving = PreviewData.model(ticks: ["airpods"])
        try arriving.devices.makeDefault(speakers)
        arriving.problems.show("Couldn't play here.", about: .speaker(uid: airPods.uid))
        try macOSMoves(arriving, OutputMove(to: airPods, arrived: true))
        #expect(arriving.problems.current == nil)
    }

    @Test func pickingASpeakerInTheSoundMenuLeavesJustThatOneTicked() throws {
        let model = PreviewData.model()
        try macOSMoves(model, OutputMove(to: airPods))
        #expect(model.rooms.activeOutputs == [airPods])
        #expect(model.devices.defaultOutputID == airPods.id)
    }

    @Test func pickingKodamaInTheSoundMenuBringsBackTheLastSet() throws {
        let model = PreviewData.model(ticks: ["airpods"], kodamaOutputStatus: .installed)
        try macOSMoves(model, OutputMove(to: PreviewData.kodamaOutput))
        #expect(model.rooms.activeOutputs == [speakers, klipsch])
        #expect(model.devices.defaultOutputID == PreviewData.kodamaOutput.id)
    }

    @Test func aDefaultThatDisappearsLeavesTheTicksAlone() throws {
        var settings = PreviewData.settings
        settings.ticks = ["airpods"]
        let model = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: nil)
        try macOSMoves(model, OutputMove(to: klipsch, departed: true))
        #expect(model.rooms.isTicked(airPods))
        #expect(!model.rooms.isTicked(klipsch))
        #expect(model.devices.defaultOutputID == klipsch.id, "With every tick away, the Mac stays where macOS went")
    }

    @Test func whenTheLeadLeavesWithoutTheDriverTheMacPlaysThroughTheNextLead() throws {
        let model = KodamaModel(previewOutputs: [speakers, airPods], apps: [], settings: PreviewData.settings, defaultOutputID: nil)
        try macOSMoves(model, OutputMove(to: airPods, departed: true))
        #expect(model.rooms.isTicked(klipsch))
        #expect(!model.rooms.isTicked(airPods))
        #expect(model.devices.defaultOutputID == speakers.id)
    }

    @Test func aTickedSpeakerReconnectingDoesNotBreakTheSet() throws {
        let model = PreviewData.model(ticks: ["speakers", "klipsch", "airpods"], kodamaOutputStatus: .installed)
        try macOSMoves(model, OutputMove(to: airPods, arrived: true))
        #expect(model.rooms.activeOutputs == [speakers, klipsch, airPods])
        #expect(model.devices.defaultOutputID == PreviewData.kodamaOutput.id)
    }

    @Test func launchTakesASpeakerPickedWhileKodamaWasClosed() {
        let model = KodamaModel(previewOutputs: [speakers, klipsch, airPods], apps: [], settings: PreviewData.settings, defaultOutputID: airPods.id)
        model.rooms.startUp()
        #expect(model.rooms.activeOutputs == [airPods])
    }

    @Test func launchKeepsTheTicksWhenTheMacFellBackToItsSpeakers() {
        var settings = PreviewData.settings
        settings.ticks = ["klipsch", "airpods"]
        let model = KodamaModel(previewOutputs: [speakers, airPods], apps: [], settings: settings, defaultOutputID: speakers.id)
        model.rooms.startUp()
        #expect(model.rooms.isTicked(klipsch))
        #expect(model.rooms.activeOutputs == [airPods])
    }

    @Test func theFirstLaunchTicksTheMacsOutput() {
        var settings = PreviewData.settings
        settings.ticks = []
        let model = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: speakers.id)
        model.rooms.startUp()
        #expect(model.rooms.activeOutputs == [speakers])
    }

    @Test func launchBringsBackTheSpeakersKodamaQuitWith() {
        let model = KodamaModel(
            previewOutputs: [speakers, klipsch], apps: [], settings: PreviewData.settings, defaultOutputID: klipsch.id, kodamaOutputStatus: .installed)
        model.rooms.startUp()
        #expect(model.rooms.activeOutputs == [speakers, klipsch])
        #expect(model.devices.defaultOutputID == PreviewData.kodamaOutput.id)
    }

    // MARK: - Speakers that are away

    @Test func aTickedSpeakerThatIsAwayIsListedAsNotConnected() {
        let store = SettingsStore(preview: PreviewData.settings)
        let before = KodamaModel(previewOutputs: [speakers, klipsch, airPods, PreviewData.display], apps: [], store: store, defaultOutputID: klipsch.id)
        before.rooms.toggle(airPods)
        store.settings.ticks.insert(PreviewData.display.uid)
        store.settings.speakerNames[PreviewData.display.uid] = PreviewData.display.name
        let after = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], store: store, defaultOutputID: klipsch.id)
        #expect(after.rooms.awaySpeakers == [AwaySpeaker(uid: "airpods", name: "AirPods Pro")])
        #expect(after.rooms.activeOutputs == [speakers, klipsch])
    }

    @Test func anAwaySpeakersTickCanComeOff() {
        let store = SettingsStore(preview: PreviewData.settings)
        KodamaModel(previewOutputs: [speakers, klipsch, airPods], apps: [], store: store, defaultOutputID: klipsch.id).rooms.toggle(airPods)
        let model = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], store: store, defaultOutputID: klipsch.id)
        let airPodsAway = AwaySpeaker(uid: "airpods", name: "AirPods Pro")
        model.rooms.untick(airPodsAway.uid)
        #expect(model.rooms.awaySpeakers.isEmpty)
        #expect(model.rooms.activeOutputs == [speakers, klipsch])

        var alone = PreviewData.settings
        alone.ticks = ["airpods"]
        alone.speakerNames = ["airpods": "AirPods Pro"]
        let last = KodamaModel(previewOutputs: [speakers], apps: [], settings: alone, defaultOutputID: speakers.id)
        last.rooms.untick(airPodsAway.uid)
        #expect(last.rooms.awaySpeakers == [airPodsAway])
    }

    @Test func pickingKodamaWhileEveryTickIsAwayLeavesItForTheMacsSpeakers() throws {
        for ticks: Set<String> in [["airpods"], ["klipsch", "airpodsmax"]] {
            var settings = PreviewData.settings
            settings.ticks = ticks
            settings.lastTogether = ["klipsch", "airpodsmax"]
            let model = KodamaModel(previewOutputs: [speakers, airPods], apps: [], settings: settings, defaultOutputID: nil, kodamaOutputStatus: .installed)
            try macOSMoves(model, OutputMove(to: PreviewData.kodamaOutput))
            #expect(model.rooms.activeOutputs.isEmpty)
            #expect(model.devices.defaultOutputID == speakers.id)
        }
    }

    @Test func launchLeavesTheMacWhereMacOSWentWhileEveryTickIsAway() {
        var settings = PreviewData.settings
        settings.ticks = ["klipsch", "airpodsmax"]
        let model = KodamaModel(previewOutputs: [speakers, airPods], apps: [], settings: settings, defaultOutputID: airPods.id)
        model.rooms.startUp()
        #expect(model.rooms.isTicked(klipsch))
        #expect(model.devices.defaultOutputID == airPods.id)
    }

    @Test func theOutputYouHearWhileEveryTickIsAwayHasASlider() {
        var settings = PreviewData.settings
        settings.ticks = ["airpods"]
        let model = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: klipsch.id)
        #expect(model.rooms.volume(for: klipsch) != nil)
        #expect(model.rooms.volume(for: speakers) == nil)
    }

    @Test func aTickedSpeakerThatComesBackPlaysAgain() {
        var settings = PreviewData.settings
        settings.ticks = ["klipsch"]
        let model = KodamaModel(previewOutputs: [speakers, klipsch, airPods], apps: [], settings: settings, defaultOutputID: speakers.id)
        model.rooms.followOutputs(arrivals: [airPods])
        #expect(model.devices.defaultOutputID == speakers.id)
        model.rooms.followOutputs(arrivals: [klipsch])
        #expect(model.devices.defaultOutputID == klipsch.id)
    }

    @Test func clickingAPresentSpeakerWhileEveryTickIsAwayPlaysOnlyThere() {
        var settings = PreviewData.settings
        settings.ticks = ["klipsch", "airpodsmax"]
        let model = KodamaModel(previewOutputs: [speakers, airPods], apps: [], settings: settings, defaultOutputID: speakers.id)
        model.rooms.toggle(airPods)
        #expect(model.rooms.activeOutputs == [airPods])
        #expect(!model.rooms.playsTogether)
    }

    @Test func theLeadIsTheWirelessSpeakerElseTheBuiltInOne() {
        let model = PreviewData.model()
        #expect(model.rooms.leadSpeaker == klipsch)
        model.rooms.toggle(klipsch)
        #expect(model.rooms.leadSpeaker == speakers)
    }

    @Test func measurementsTakenWithTodaysLeadLineTheSpeakersUp() throws {
        var settings = PreviewData.settings
        settings.alignments[0].measuredLeadUID = "klipsch"
        let model = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: klipsch.id)
        #expect(!model.rooms.needsCalibration)
        #expect(model.rooms.measurement(for: klipsch) != nil)
        #expect(try #require(model.rooms.delay(for: klipsch)) == 0.2685 - 0.2496)
        #expect(model.rooms.delay(for: speakers) == 0)
    }

    @Test func measurementsTakenWithAnotherLeadAreIgnored() {
        let model = PreviewData.model()
        #expect(model.rooms.needsCalibration)
        #expect(model.rooms.measurement(for: klipsch) == nil)
        #expect(model.rooms.delay(for: klipsch) == 0)
    }

    @Test func listeningToTheMusicAlignsSpeakersUntilAnotherLeads() throws {
        let model = PreviewData.model()
        #expect(model.rooms.needsCalibration)
        model.rooms.follow(["klipsch": 0, "speakers": 0.12])
        #expect(model.rooms.needsCalibration, "Not before they're heard in step")
        model.rooms.keepInStep()
        #expect(!model.rooms.needsCalibration)
        #expect(model.rooms.delays == ["klipsch": 0, "speakers": 0.12])

        let saved = try JSONDecoder().decode(KodamaSettings.self, from: JSONEncoder().encode(model.store.settings))
        #expect(saved.alignments == model.store.settings.alignments)
        model.store.settings.alignments[0].listenedLeadUID = "speakers"
        #expect(model.rooms.needsCalibration)
    }

    @Test func howASpeakerSettlesIsRememberedUntilAnotherLeads() throws {
        let model = PreviewData.model()
        let curve = try #require(SettlingCurve([.init(time: 10, latency: 0.19), .init(time: 60, latency: 0.23)]))
        model.rooms.keepInStep(settling: ["klipsch": curve])
        let saved = try JSONDecoder().decode(KodamaSettings.self, from: JSONEncoder().encode(model.store.settings))
        #expect(saved.alignments == model.store.settings.alignments)
        model.rooms.recordCalibration(CalibrationOutcome(), leadUID: "klipsch")
        model.rooms.keepInStep()
        #expect(model.rooms.settlingCurves == ["klipsch": curve], "Aligning says nothing about how it settles")
        model.store.settings.alignments[0].settlingLeadUID = "speakers"
        #expect(model.rooms.settlingCurves.isEmpty)
    }

    @Test func aSettlingSpeakerPlaysLaterForNow() {
        let model = PreviewData.model()
        model.rooms.makeUp(for: ["klipsch": 0.04])
        #expect(model.rooms.delay(for: klipsch) == 0.04)
        model.rooms.follow(["speakers": 0.01])
        #expect(abs(model.rooms.delay(for: klipsch)! - 0.03) < 1e-9)
        model.rooms.keepInStep()
        model.rooms.makeUp(for: [:])
        #expect(model.rooms.delay(for: klipsch) == 0)
        #expect(model.rooms.delay(for: speakers) == 0.01, "What it needed while settling isn't saved")
    }

    @Test func savingDelaysNeverChangesThem() {
        let model = PreviewData.model()
        model.store.settings.alignments[0].drifts = ["klipsch": -0.02]
        let before = model.rooms.delays
        model.rooms.keepInStep()
        #expect(model.rooms.delays == before)
    }

    @Test func whatASettlingSpeakerNeededIsNotSaved() {
        let model = PreviewData.model()
        let saved = model.store.settings.alignments
        model.rooms.follow(["klipsch": 0, "speakers": 0.12])
        model.rooms.follow(["klipsch": 0.05, "speakers": 0])
        #expect(abs(model.rooms.delay(for: speakers)! - 0.07) < 1e-9, "Nobody waits for the wait they share")
        #expect(model.rooms.delay(for: klipsch) == 0)
        #expect(model.store.settings.alignments == saved)
        model.rooms.stopFollowing()
        #expect(model.rooms.delay(for: speakers) == 0)
    }

    @Test func aStepMovesASpeakerSliderAndStopsAtTheTop() throws {
        let model = PreviewData.model()
        model.rooms.changeVolume(of: klipsch, by: 0.05)
        #expect(try abs(#require(model.rooms.volume(for: klipsch)) - 0.65) < 0.0001)
        model.rooms.changeVolume(of: klipsch, by: 1)
        #expect(model.rooms.volume(for: klipsch) == 1)
    }

    @Test func draggingASpeakerToTheLeftEndMutesItAtTheLevelTheGestureStartedFrom() {
        let model = PreviewData.model()
        model.rooms.setVolume(0.02, for: klipsch, gestureStart: 0.6)
        model.rooms.setVolume(0, for: klipsch, gestureStart: 0.6)
        #expect(model.rooms.isMuted(klipsch))
        #expect(model.rooms.volume(for: klipsch) == 0)
        model.rooms.toggleMute(klipsch)
        #expect(!model.rooms.isMuted(klipsch))
        #expect(model.rooms.volume(for: klipsch) == 0.6)
    }

    @Test func aSpeakerTurnedDownToNothingElsewhereIsMutedAndUnmutingBringsItBack() {
        let model = PreviewData.model()
        model.devices.writeVolume(0, to: klipsch)
        #expect(model.rooms.isMuted(klipsch))
        model.rooms.toggleMute(klipsch)
        #expect(!model.rooms.isMuted(klipsch))
        #expect(model.rooms.volume(for: klipsch) == Rooms.unmutedFromSilence)
    }

    @Test func aStepUpFromMutedStartsAtTheLeftEnd() throws {
        let model = PreviewData.model()
        model.rooms.toggleMute(klipsch)
        model.rooms.changeVolume(of: klipsch, by: 0.05)
        #expect(!model.rooms.isMuted(klipsch))
        #expect(try abs(#require(model.rooms.volume(for: klipsch)) - 0.05) < 0.0001)
        model.rooms.changeVolume(of: klipsch, by: -0.05)
        #expect(model.rooms.isMuted(klipsch))
    }

    @Test func aSpeakerTickedAloneHasTheOnlySlider() {
        let model = PreviewData.model(ticks: ["klipsch"])
        #expect(model.rooms.volume(for: klipsch) == 0.6)
        #expect(model.rooms.volume(for: speakers) == nil)
    }

    @Test func aSpeakerNotTickedHasNoSliderToMove() {
        let model = PreviewData.model()
        let airPods = PreviewData.airPods
        #expect(model.rooms.volume(for: airPods) == nil)
        model.rooms.changeVolume(of: airPods, by: 0.05)
        #expect(model.devices.hardwareVolumes[airPods.id] == 0.6)
    }

    @Test func aSpeakerWithoutItsOwnVolumeIsSetInKodamasMix() {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.rooms.show(display)
        model.rooms.toggle(display)
        #expect(model.rooms.volume(for: display) == 1)
        #expect(model.devices.kodamaGains.isEmpty)
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        model.rooms.setVolume(0.4, for: display)
        #expect(model.devices.kodamaGains == [display.uid: 0.4])
        model.rooms.toggleMute(display)
        #expect(model.devices.kodamaGains == [display.uid: 0])
        model.rooms.setVolume(0.5, for: display)
        #expect(model.devices.kodamaGains == [display.uid: 0.5])
        #expect(changes == [.engines, .mix, .mix, .mix])
    }

    @Test func aMonitorPlayingAloneHasKodamasVolume() {
        let model = monitorModel(ticks: ["display"])
        let display = PreviewData.display
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        #expect(model.rooms.volume(for: display) == 1)
        model.rooms.setVolume(0.4, for: display)
        model.rooms.setVolume(0.3, for: display)
        #expect(model.devices.kodamaGains == [display.uid: 0.3])
        #expect(changes == [.engines, .mix])
        #expect(!model.rooms.isSoundMuted)
        model.rooms.toggleMute(display)
        #expect(model.rooms.isMuted(display))
        #expect(model.rooms.isSoundMuted)
    }

    @Test func aMonitorKeepsItsVolumeWhenItsTickComesOffAndBack() {
        let model = monitorModel(ticks: ["speakers", "klipsch"])
        let display = PreviewData.display
        model.rooms.toggle(display)
        model.rooms.setVolume(0.4, for: display)
        model.rooms.toggle(display)
        model.rooms.toggle(display)
        #expect(model.rooms.volume(for: display) == 0.4)
    }

    @Test func theVolumeKeysMoveASpeakerWithoutItsOwnVolumeWithTheRest() throws {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.rooms.show(display)
        model.rooms.toggle(display)
        model.rooms.setVolume(0.5, for: display)
        model.devices.writeVolume(0.3, to: klipsch)
        model.rooms.followOutputLevel()
        #expect(try abs(#require(model.rooms.volume(for: display)) - 0.25) < 0.0001)
        model.devices.writeMute(true, to: klipsch)
        model.rooms.followOutputLevel()
        #expect(model.rooms.isMuted(display))
    }

    /// The preview speakers with the display shown and `ticks` playing.
    private func monitorModel(ticks: Set<String>) -> KodamaModel {
        var settings = PreviewData.settings
        settings.hiddenOutputs = []
        settings.ticks = ticks
        return KodamaModel(
            previewOutputs: [speakers, klipsch, PreviewData.display], apps: [], settings: settings,
            defaultOutputID: ticks.count == 1 ? PreviewData.display.id : klipsch.id)
    }

    @Test func movingAMutedSpeakersSliderUnmutesIt() {
        let model = PreviewData.model()
        model.rooms.toggleMute(klipsch)
        #expect(model.rooms.isMuted(klipsch))
        model.rooms.setVolume(0.5, for: klipsch)
        #expect(!model.rooms.isMuted(klipsch))
    }

    @Test func soundIsMutedOnlyWhenEverythingYouHearIs() {
        let model = PreviewData.model()
        model.rooms.toggleMute(speakers)
        #expect(!model.rooms.isSoundMuted)
        model.rooms.toggleMute(klipsch)
        #expect(model.rooms.isSoundMuted)

        let alone = PreviewData.model(ticks: ["klipsch"])
        #expect(!alone.rooms.isSoundMuted)
        alone.rooms.toggleMute(klipsch)
        #expect(alone.rooms.isSoundMuted)
    }

    @Test func eachActionTellsTheAudioWhatChanged() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.rooms.changed = { changes.append($0) }

        model.rooms.toggle(airPods)
        #expect(changes == [.engines])
        changes = []
        model.rooms.playOnly(airPods)
        #expect(changes == [.engines])
    }

    @Test func aSetThatCannotStartPlaysThroughItsLeadAndSaysWhy() {
        let model = PreviewData.model(ticks: ["speakers", "klipsch", "airpods"], kodamaOutputStatus: .installed)
        model.rooms.holdToLead(because: "No engine.")
        #expect(model.rooms.isTicked(speakers) && model.rooms.isTicked(klipsch) && model.rooms.isTicked(airPods))
        #expect(model.rooms.outputsInSync == nil)
        #expect(model.devices.defaultOutputID == klipsch.id)
        #expect(model.rooms.holdReason(for: klipsch) == "No engine.")
        #expect(model.rooms.holdReason(for: speakers) == nil)
        #expect(!model.rooms.isWaiting(klipsch))
        #expect(model.rooms.isWaiting(speakers))
        #expect(model.rooms.isWaiting(airPods))
        #expect(!model.rooms.isWaiting(PreviewData.airPodsMax), "Not ticked, so not waiting to play")
        #expect(model.rooms.volume(for: klipsch) != nil)
        #expect(model.rooms.volume(for: speakers) == nil, "Only the lead plays, so only it has a slider")

        model.rooms.hide(airPods)
        #expect(!model.rooms.isWaiting(speakers))
        #expect(model.rooms.outputsInSync == [speakers, klipsch], "Other speakers try again")
        #expect(model.devices.defaultOutputID == PreviewData.kodamaOutput.id)
        #expect(model.rooms.holdReason(for: klipsch) == nil)
        model.rooms.show(airPods)
        #expect(model.rooms.outputsInSync == [speakers, klipsch, airPods], "The hold doesn't come back with the speaker")

        model.rooms.holdToLead(because: "No engine.")
        model.rooms.toggle(airPods)
        model.rooms.toggle(airPods)
        #expect(model.rooms.outputsInSync == [speakers, klipsch, airPods], "Ticking tries again")
    }

    @Test func speakersHeldToTheirLeadPlayTogetherAgainWhenOneLeaves() {
        let model = PreviewData.model(ticks: ["speakers", "klipsch", "airpods"], kodamaOutputStatus: .installed)
        model.rooms.holdToLead(because: "No engine.")
        model.devices.hide(airPods)
        model.rooms.followOutputs(arrivals: [])
        #expect(model.rooms.outputsInSync == [speakers, klipsch])
        #expect(model.devices.defaultOutputID == PreviewData.kodamaOutput.id)
    }

    @Test func anAlignmentReplacesMeasurementsFromAnotherLead() {
        let model = model(measuredWith: "speakers")
        var changes: [AudioChange] = []
        model.rooms.changed = { changes.append($0) }
        model.rooms.follow(["speakers": 0.001])
        let fresh = ["speakers": Measurement(latency: 0.27, spread: 0), "klipsch": Measurement(latency: 0.25, spread: 0)]
        model.rooms.recordCalibration(CalibrationOutcome(measurements: fresh), leadUID: "klipsch")
        #expect(model.rooms.alignment?.measurements == fresh)
        #expect(model.rooms.alignment?.measuredLeadUID == "klipsch")
        #expect(model.rooms.alignment?.drifts.isEmpty == true)
        #expect(changes == [.mix, .mix])
    }

    @Test func anAlignmentWithTheSameLeadKeepsOtherSpeakersButDropsUnsteadyOnes() throws {
        let model = model(measuredWith: "klipsch")
        let speakersBefore = try #require(model.rooms.measurement(for: speakers))
        let klipschNow = Measurement(latency: 0.25, spread: 0)
        model.rooms.recordCalibration(CalibrationOutcome(measurements: ["klipsch": klipschNow]), leadUID: "klipsch")
        #expect(model.rooms.alignment?.measurements == ["klipsch": klipschNow, "speakers": speakersBefore])
        model.rooms.recordCalibration(CalibrationOutcome(measurements: ["klipsch": klipschNow], unsteady: ["speakers"]), leadUID: "klipsch")
        #expect(model.rooms.alignment?.measurements == ["klipsch": klipschNow])
    }

    /// The sample speakers playing together, measured with `lead`.
    private func model(measuredWith lead: String) -> KodamaModel {
        var settings = PreviewData.settings
        settings.alignments[0].measuredLeadUID = lead
        return KodamaModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: klipsch.id)
    }

    @Test func anAlignmentBelongsToTheExactSetOfSpeakersPlaying() throws {
        let model = PreviewData.model()
        let pair = ["speakers": Measurement(latency: 0.27, spread: 0), "klipsch": Measurement(latency: 0.25, spread: 0)]
        model.rooms.recordCalibration(CalibrationOutcome(measurements: pair), leadUID: "klipsch")
        model.rooms.toggle(airPods)
        let trio = ["speakers": Measurement(latency: 0.28, spread: 0), "klipsch": Measurement(latency: 0.26, spread: 0), "airpods": Measurement(latency: 0.31, spread: 0)]
        model.rooms.recordCalibration(CalibrationOutcome(measurements: trio), leadUID: try #require(model.rooms.leadSpeaker).uid)
        #expect(model.rooms.measurement(for: klipsch) == trio["klipsch"])
        model.rooms.toggle(airPods)
        #expect(model.rooms.measurement(for: klipsch) == pair["klipsch"])
    }
}
