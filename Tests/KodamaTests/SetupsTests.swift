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
        #expect(try JSONDecoder().decode(KodamaSettings.self, from: JSONEncoder().encode(settings)) == settings)
        let older = try JSONDecoder().decode(KodamaSettings.self, from: Data(#"{"ticks":["speakers"]}"#.utf8))
        #expect(older.listensForSync && older.setups.isEmpty)
    }

    /// macOS gives an AirPlay speaker another ID each time you pick it in Control Center.
    @Test func anAirPlayConnectionThatEndedIsForgotten() throws {
        let store = newStore(ticks: ["speakers"])
        // Picked on its own, along with the Mac, and only looked at.
        for connection in 1...3 {
            let airPlay = AudioDevice(id: 20, uid: "airplay-\(connection)", name: "AirPlay", transport: .airPlay, outputChannels: 2, inputChannels: 0)
            let connected = model([speakers, airPlay], store, playing: airPlay)
            connected.rooms.followSetup()
            if connection < 3 {
                connected.rooms.playOnly(airPlay)
            }
            if connection == 2 {
                connected.rooms.toggle(speakers)
            }
            connected.rooms.outputsWillChange(now: later)

            let ended = model([speakers], store, playing: speakers)
            ended.rooms.followSetup()
            ended.rooms.followOutputs(arrivals: [])
            #expect(ended.rooms.activeOutputs == [speakers])
            #expect(ended.rooms.absentSpeakers.isEmpty && ended.rooms.awaySpeakers.isEmpty)
        }
        #expect(!store.settings.setups.contains { $0.connected != ["speakers"] })
    }

    @Test func launchForgetsAirPlayConnectionsLeftFromBefore() {
        var settings = KodamaSettings()
        settings.ticks = ["old"]
        settings.lastTogether = ["older", "speakers"]
        settings.speakerNames = ["old": "AirPlay", "older": "AirPlay", "klipsch": "Klipsch KD-400"]
        settings.setups = [Setup(connected: ["speakers", "klipsch"], ticks: ["klipsch"], volumes: [:])]
        let model = KodamaModel(previewOutputs: [speakers], apps: [], settings: settings, defaultOutputID: speakers.id)
        model.rooms.startUp()
        #expect(model.rooms.activeOutputs == [speakers])
        #expect(model.rooms.absentSpeakers.map(\.name) == ["Klipsch KD-400"])
    }

    @Test func forgettingASpeakerDropsWhatKodamaKeptAboutIt() {
        var settings = PreviewData.settings
        settings.speakerNames = ["klipsch": "Klipsch KD-400"]
        settings.appRoutes = ["Music": "klipsch", "Zoom": "airpods"]
        settings.looks = ["klipsch": Look(name: "Den"), "airpods": Look(hat: .acorn)]
        settings.setups = [
            Setup(connected: ["speakers", "klipsch"], ticks: ["speakers", "klipsch"], volumes: [:]),
            Setup(connected: ["speakers", "airpods"], ticks: ["airpods", "klipsch"], volumes: [:]),
        ]
        let store = SettingsStore(preview: settings)
        model([speakers, klipsch], store).rooms.forget("klipsch")
        #expect(store.settings == settings, "One that's connected stays")

        let away = model([speakers], store, playing: speakers)
        away.rooms.forget("klipsch")
        #expect(away.rooms.absentSpeakers.isEmpty)
        #expect(away.rooms.activeOutputs == [speakers])
        #expect(store.settings.alignments.isEmpty)
        #expect(store.settings.appRoutes == ["Zoom": "airpods"])
        #expect(store.settings.looks == ["airpods": Look(hat: .acorn)])
        #expect(!store.settings.setups.contains { $0.connected.contains("klipsch") })
        #expect(store.settings.setups.contains { $0.ticks == ["airpods"] })
        let back = model([speakers, airPods], store)
        back.rooms.followSetup()
        #expect(back.rooms.playingSet == ["airpods"], "Another setup doesn't bring it back")
    }

    @Test func aSpeakerYouNamedKeepsItsNameAndItsBody() throws {
        let store = newStore(ticks: ["speakers", "airpods"])
        let here = model([speakers, airPods], store)
        store.settings.looks["airpods"] = Look(name: "Mine", wood: .walnut, hat: .sprout)
        here.rooms.outputsWillChange(now: later)
        here.rooms.followOutputs(arrivals: [])
        store.settings = try JSONDecoder().decode(KodamaSettings.self, from: JSONEncoder().encode(store.settings))
        for model in [here, model([speakers], store)] {
            let known = try #require(model.knownSpeakers.first { $0.id == "airpods" })
            #expect(known.name == "Mine" && known.macName == airPods.name && known.shape == .buds)
        }
        #expect(model([speakers], store).rooms.awaySpeakers.map(\.name) == ["Mine"])
        store.settings.looks["airpods"]?.rename(" ")
        #expect(model([speakers], store).rooms.awaySpeakers.map(\.name) == [airPods.name])
    }

    @Test func aSpeakerThatIsntHereKnocksOnTheMac() throws {
        let store = newStore(ticks: ["speakers", "klipsch"])
        store.settings.kodamaVolumes = ["klipsch": 0.5]
        let here = model([klipsch, speakers], store)
        here.rooms.outputsWillChange(now: later)
        here.rooms.followOutputs(arrivals: [])
        for (outputs, heard, gain) in [([klipsch, speakers], klipsch, 0.5), ([airPods, speakers], speakers, 0.5)] as [([AudioDevice], AudioDevice, Float)] {
            let model = model(outputs, store)
            let klipsch = try #require(model.knownSpeakers.first { $0.id == "klipsch" })
            let knock = try #require(model.knock(of: klipsch))
            #expect(knock.output == heard && knock.gain == gain)
        }
    }

    @Test func aHiddenSpeakerThatLeftCanBeForgotten() {
        let store = newStore(ticks: ["speakers"])
        store.settings.speakerNames = ["klipsch": "Klipsch KD-400"]
        store.settings.hiddenOutputs = ["klipsch"]
        let model = model([speakers], store, playing: speakers)
        #expect(model.rooms.absentSpeakers.map(\.uid) == ["klipsch"])
        model.rooms.forget("klipsch")
        #expect(model.rooms.absentSpeakers.isEmpty && store.settings.hiddenOutputs.isEmpty)
    }

    @Test func forgettingTheOnlyTickedSpeakerPlaysWhereTheMacDoes() {
        var settings = KodamaSettings()
        settings.ticks = ["klipsch"]
        settings.speakerNames = ["klipsch": "Klipsch KD-400"]
        let model = KodamaModel(previewOutputs: [speakers, airPods], apps: [], settings: settings, defaultOutputID: airPods.id)
        model.rooms.forget("klipsch")
        #expect(model.rooms.activeOutputs == [airPods])
    }
}
