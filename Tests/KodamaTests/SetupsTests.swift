import Foundation
import Testing

/// Who plays, and how loud, for each set of speakers connected.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SetupsTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch
    private let airPods = PreviewData.airPods
    private let later = ContinuousClock.now + .seconds(60)

    /// Kodama with other speakers connected, sharing what it remembers.
    private func model(_ outputs: [AudioDevice], _ store: SettingsStore, playing output: AudioDevice? = nil) -> KodamaModel {
        KodamaModel(previewOutputs: outputs, apps: [], store: store, defaultOutputID: output?.id)
    }

    private func newStore(ticks: Set<String>) -> SettingsStore {
        var settings = KodamaSettings()
        settings.ticks = ticks
        return SettingsStore(preview: settings)
    }

    @Test func eachSetupBringsItsOwnSpeakersBack() {
        let store = newStore(ticks: ["speakers", "klipsch"])
        model([speakers, klipsch], store).rooms.outputsWillChange(now: later)

        let out = model([speakers], store)
        out.rooms.followSetup()
        out.rooms.playOnly(speakers)
        #expect(store.settings.ticks == ["speakers"])

        let home = model([speakers, klipsch], store)
        home.rooms.followSetup()
        #expect(home.rooms.activeOutputs == [speakers, klipsch])
        #expect(home.devices.defaultOutputID == klipsch.id)
    }

    @Test func aSetupBringsItsVolumesBack() {
        let store = newStore(ticks: ["speakers", "klipsch"])
        let desk = model([speakers, klipsch], store)
        desk.rooms.setVolume(0.3, for: speakers)
        desk.rooms.setVolume(0.8, for: klipsch)
        desk.rooms.outputsWillChange(now: later)

        let back = model([speakers, klipsch], store)
        back.rooms.followSetup()
        #expect(back.devices.volume(of: speakers) == 0.3)
        #expect(back.devices.volume(of: klipsch) == 0.8)
    }

    @Test func macOSSwitchingToAnArrivalLeavesTheSetupAsItWas() throws {
        let store = newStore(ticks: ["speakers"])
        model([speakers, airPods], store).rooms.playOnly(speakers)
        model([speakers], store).rooms.followSetup()

        let back = model([speakers, airPods], store)
        back.rooms.followSetup()
        try back.devices.makeDefault(airPods)
        back.rooms.defaultOutputMoved(OutputMove(to: airPods, arrived: true))
        #expect(store.settings.ticks == ["speakers"])
        #expect(store.settings.setups.last { $0.connected == ["speakers", "airpods"] }?.ticks == ["speakers"])
        #expect(back.devices.defaultOutputID == speakers.id)

        try back.devices.makeDefault(airPods)
        back.rooms.defaultOutputMoved(OutputMove(to: airPods, arrived: true))
        #expect(store.settings.ticks == ["airpods"], "The second move is your pick")
    }

    @Test func restartingCoreAudioForTheDriverKeepsYourSpeakers() {
        let store = newStore(ticks: ["klipsch"])
        store.settings.lastConnected = ["speakers", "klipsch"]
        let model = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], store: store, defaultOutputID: speakers.id)
        model.rooms.startUp(soundRestarted: true)
        #expect(store.settings.ticks == ["klipsch"])
        #expect(model.devices.defaultOutputID == klipsch.id)
    }

    @Test func theSetupIsKeptBeforeTheDriverChanges() {
        let store = newStore(ticks: ["klipsch"])
        model([speakers, klipsch], store).soundMenu.run { throw CancellationError() }
        #expect(store.settings.setups.map(\.ticks) == [["klipsch"]])
    }

    @Test func aSetupComingBackClearsAnOldProblem() {
        let store = newStore(ticks: ["speakers"])
        model([speakers, klipsch], store).rooms.playOnly(klipsch)
        model([speakers], store).rooms.followSetup()
        let back = model([speakers, klipsch], store)
        back.problems.show("Couldn't hear Klipsch.", about: .align)
        back.rooms.followSetup()
        #expect(back.problems.problem(about: .align) == nil)
    }

    @Test func turningMemoryOnStartsWithTheSetupYouAreIn() {
        let store = newStore(ticks: ["klipsch"])
        store.settings.remembersSetups = false
        model([speakers, klipsch], store).rooms.setRemembersSetups(true)
        #expect(store.settings.setups.map(\.ticks) == [["klipsch"]])
    }

    @Test func pickingKodamaBringsBackTheSetupThatReturned() {
        let store = newStore(ticks: ["speakers", "klipsch"])
        model([speakers, klipsch], store).rooms.outputsWillChange(now: later)
        let out = model([speakers, airPods], store)
        out.rooms.followSetup()
        out.rooms.playOnly(speakers)
        out.rooms.toggle(airPods)

        let desk = model([speakers, klipsch], store)
        desk.rooms.followSetup()
        #expect(store.settings.lastTogether == ["speakers", "klipsch"])
    }

    @Test func theMacMovingToAnotherSpeakerIsNoVolumeKey() throws {
        let desk = model([speakers, klipsch], newStore(ticks: ["speakers", "klipsch"]), playing: speakers)
        desk.devices.writeVolume(0.3, to: speakers)
        desk.devices.writeVolume(0.2, to: klipsch)
        desk.rooms.rememberBalance()
        try desk.devices.makeDefault(klipsch)
        desk.rooms.followOutputLevel()
        #expect(desk.devices.volume(of: speakers) == 0.3)
        #expect(desk.devices.volume(of: klipsch) == 0.2)
    }

    @Test func aSpeakerChangingItsFormatDoesNotBringTheSetupBackAgain() {
        let store = newStore(ticks: ["speakers"])
        let desk = model([speakers, klipsch], store)
        desk.rooms.setVolume(0.8, for: speakers)
        desk.rooms.outputsWillChange(now: later)
        desk.rooms.followSetup()
        desk.rooms.setVolume(0.1, for: speakers)
        desk.rooms.followSetup()
        #expect(desk.devices.volume(of: speakers) == 0.1)
    }

    @Test func speakersConnectingOneByOneLeaveNoSetupBehind() {
        let store = newStore(ticks: ["speakers"])
        model([speakers, airPods], store).rooms.outputsWillChange(now: .now + .seconds(1))
        #expect(store.settings.setups.isEmpty)
    }

    @Test func aSetupKodamaNeverSawKeepsTheTicks() {
        let store = newStore(ticks: ["speakers", "klipsch"])
        model([speakers, klipsch], store).rooms.outputsWillChange(now: later)
        model([speakers, klipsch, airPods], store).rooms.followSetup()
        #expect(store.settings.ticks == ["speakers", "klipsch"])
    }

    @Test func tickingChangesOnlyTheSetupYouAreIn() {
        let store = newStore(ticks: ["speakers", "klipsch"])
        model([speakers, klipsch, airPods], store).rooms.playOnly(airPods)
        model([speakers, klipsch], store).rooms.playOnly(klipsch)
        model([speakers, klipsch, airPods], store).rooms.followSetup()
        #expect(store.settings.ticks == ["airpods"])
    }

    @Test func turnedOffTheTicksStayPut() {
        let store = newStore(ticks: ["speakers"])
        model([speakers, klipsch], store).rooms.playOnly(klipsch)
        model([speakers], store).rooms.playOnly(speakers)
        store.settings.remembersSetups = false
        model([speakers, klipsch], store).rooms.followSetup()
        #expect(store.settings.ticks == ["speakers"])
    }

    @Test func launchingInAnotherSetupBringsItBack() {
        let store = newStore(ticks: ["klipsch"])
        model([speakers, klipsch], store).rooms.playOnly(klipsch)
        let out = model([speakers], store, playing: speakers)
        out.rooms.startUp()
        out.rooms.playOnly(speakers)

        let home = model([speakers, klipsch], store, playing: speakers)
        home.rooms.startUp()
        #expect(home.rooms.activeOutputs == [klipsch])
    }

    @Test func launchingInTheSameSetupStillTakesASpeakerPickedMeanwhile() {
        let store = newStore(ticks: ["klipsch"])
        let before = model([speakers, klipsch], store, playing: klipsch)
        before.rooms.startUp()
        before.rooms.playOnly(klipsch)
        let after = model([speakers, klipsch], store, playing: speakers)
        after.rooms.startUp()
        #expect(after.rooms.activeOutputs == [speakers])
    }

    @Test func setupsSurviveARelaunchAndOlderSavesStillLoad() throws {
        var settings = KodamaSettings()
        settings.ticks = ["speakers"]
        settings.setups = [Setup(connected: ["speakers"], ticks: ["speakers"], volumes: ["speakers": 0.4])]
        settings.remembersSetups = false
        #expect(try JSONDecoder().decode(KodamaSettings.self, from: JSONEncoder().encode(settings)) == settings)
        let older = try JSONDecoder().decode(KodamaSettings.self, from: Data(#"{"ticks":["speakers"]}"#.utf8))
        #expect(older.remembersSetups && older.listensForSync && older.setups.isEmpty)
    }
}
