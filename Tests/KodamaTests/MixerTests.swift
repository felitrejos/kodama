import KodamaCore
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MixerTests {
    private func app(_ name: String, in model: KodamaModel) throws -> AudioApp {
        try #require(model.mixer.apps.first { $0.name == name })
    }

    @Test func appsKeepTheirPlaceByNameWhetherOrNotTheyPlay() {
        let apps = PreviewData.apps.map { app in
            AudioApp(id: app.id, name: app.name, bundleURL: app.bundleURL, processes: app.processes, isPlaying: app.name != "Dia")
        }
        let model = KodamaModel(previewOutputs: [PreviewData.speakers], apps: apps, settings: PreviewData.settings, defaultOutputID: PreviewData.speakers.id)
        #expect(model.mixer.visibleApps.map(\.name) == ["Dia", "Discord", "Music", "Zoom"])
    }

    @Test func aHiddenAppStaysOutOfTheMenuUntilShown() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.mixer.hide(dia)
        #expect(!model.mixer.visibleApps.contains(dia))
        #expect(model.mixer.hiddenApps.map(\.name) == ["Dia"])
        model.mixer.show(appID: dia.id)
        #expect(model.mixer.visibleApps.contains(dia))
        #expect(model.mixer.hiddenApps.isEmpty)
    }

    @Test func hiddenAppsAreListedByNameWhileRunningOrInstalled() {
        let model = PreviewData.model(hiddenApps: ["com.apple.Music", "com.example.gone", "Dia"])
        #expect(model.mixer.hiddenApps.map(\.name) == ["Dia", "Music"])
    }

    @Test func hidingAnAppPutsItBackToNormal() throws {
        let model = PreviewData.model()
        let zoom = try app("Zoom", in: model)
        let discord = try app("Discord", in: model)
        model.mixer.hide(zoom)
        model.mixer.hide(discord)
        #expect(model.mixer.route(for: zoom) == nil)
        #expect(model.mixer.volume(for: discord) == 1)
        #expect(!model.mixer.isMuted(discord))
        #expect(!model.mixer.adjustedApps.contains(discord))
    }

    @Test func draggingAnAppToTheLeftEndMutesItAtTheLevelTheGestureStartedFrom() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        let start = model.mixer.sliderValue(for: dia)
        model.mixer.setSliderValue(0.01, for: dia, gestureStart: start)
        model.mixer.setSliderValue(0, for: dia, gestureStart: start)
        #expect(model.mixer.isMuted(dia))
        #expect(model.mixer.sliderValue(for: dia) == 0)
        model.mixer.toggleMute(dia)
        #expect(!model.mixer.isMuted(dia))
        #expect(abs(model.mixer.volume(for: dia) - 0.45) < 1e-6)
    }

    @Test func aStepDownToNothingMutesAndAStepUpStartsFromTheLeftEnd() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.mixer.changeVolume(of: dia, by: -1)
        #expect(model.mixer.isMuted(dia))
        #expect(model.mixer.volume(for: dia) == 0.45)
        model.mixer.changeVolume(of: dia, by: 0.05)
        #expect(!model.mixer.isMuted(dia))
        #expect(abs(model.mixer.volume(for: dia) - 0.05) < 1e-6)
    }

    @Test func anAppGoesOnlyToAConnectedSpeakerYouCanSee() throws {
        let model = PreviewData.model()
        let zoom = try app("Zoom", in: model)
        #expect(model.mixer.route(for: zoom) == PreviewData.airPods)
        #expect(model.mixer.unlistedRoute(for: zoom) == nil)
        model.mixer.setRoute(PreviewData.display, for: zoom)
        #expect(model.mixer.route(for: zoom) == nil)
        #expect(model.mixer.unlistedRoute(for: zoom) == UnlistedRoute(uid: "display", name: "LG UltraFine", symbol: "display", isHidden: true))
        model.mixer.setRoute(PreviewData.klipsch, for: zoom)
        #expect(model.mixer.route(for: zoom) == PreviewData.klipsch)
        model.mixer.setRoute(nil, for: zoom)
        #expect(model.mixer.route(for: zoom) == nil)
        #expect(model.mixer.unlistedRoute(for: zoom) == nil)
    }

    @Test func anAppSentToASpeakerThatIsAwayKeepsItsRouteByName() throws {
        let speakers = PreviewData.speakers, klipsch = PreviewData.klipsch, airPods = PreviewData.airPods
        var settings = PreviewData.settings
        settings.ticks = ["klipsch"]
        settings.appRoutes = ["Dia": "gone"]
        let store = SettingsStore(preview: settings)
        let connected = KodamaModel(previewOutputs: [speakers, klipsch, airPods], apps: PreviewData.apps, store: store, defaultOutputID: klipsch.id)
        connected.mixer.setRoute(airPods, for: try app("Zoom", in: connected))
        connected.rooms.followOutputs(arrivals: [])

        let away = KodamaModel(previewOutputs: [speakers, klipsch], apps: PreviewData.apps, store: store, defaultOutputID: klipsch.id)
        let zoom = try app("Zoom", in: away)
        #expect(away.mixer.route(for: zoom) == nil)
        #expect(away.mixer.unlistedRoute(for: zoom) == UnlistedRoute(uid: "airpods", name: airPods.name, symbol: "airpods", isHidden: false), "Its name is kept though it was never ticked")
        away.store.settings.looks["airpods"] = Look(name: "Mine")
        #expect(away.mixer.unlistedRoute(for: zoom) == UnlistedRoute(uid: "airpods", name: "Mine", symbol: "airpods", isHidden: false), "Naming it leaves its icon alone")
        #expect(away.mixer.unlistedRoute(for: try app("Dia", in: away)) == UnlistedRoute(uid: "gone", name: "Speaker", symbol: "hifispeaker.fill", isHidden: false), "Saved before Kodama kept route names")
    }

    @Test func anInstantAppMovesToTheMacsOwnSpeakersOnlyWhenTheMacPlaysElsewhere() throws {
        let speakers = PreviewData.speakers, klipsch = PreviewData.klipsch
        func model(ticks: Set<String>, defaultOutput: AudioDevice) -> KodamaModel {
            var settings = KodamaSettings()
            settings.ticks = ticks
            settings.instantApps = ["Dia"]
            return KodamaModel(previewOutputs: [speakers, klipsch], apps: PreviewData.apps, settings: settings, defaultOutputID: defaultOutput.id)
        }
        let elsewhere = [
            model(ticks: ["klipsch"], defaultOutput: klipsch), model(ticks: ["klipsch", "speakers"], defaultOutput: klipsch),
            model(ticks: ["klipsch", "speakers"], defaultOutput: speakers),
        ]
        for model in elsewhere {
            #expect(model.mixer.adjustedApps.map(\.name) == ["Dia"])
            #expect(model.mixer.destination(for: try app("Dia", in: model)) == .device(uid: "speakers"))
        }
        let own = model(ticks: ["speakers"], defaultOutput: speakers)
        #expect(own.mixer.adjustedApps.isEmpty, "Left alone, it can't be late")
        #expect(own.mixer.visibleApps.contains { $0.name == "Dia" })
    }

    @Test func anInstantAppStaysInHeadphonesPluggedIntoTheMac() throws {
        let wired = AudioDevice(id: 21, uid: "wired", name: "External Headphones", transport: .builtIn, outputChannels: 2, inputChannels: 0)
        let cases: [(ticks: Set<String>, defaultOutput: AudioDevice)] = [(["wired"], wired), (["wired", "klipsch"], PreviewData.klipsch)]
        for (ticks, defaultOutput) in cases {
            var settings = KodamaSettings()
            settings.ticks = ticks
            settings.instantApps = ["Dia"]
            let model = KodamaModel(previewOutputs: [PreviewData.speakers, wired, PreviewData.klipsch], apps: PreviewData.apps, settings: settings, defaultOutputID: defaultOutput.id)
            let dia = try app("Dia", in: model)
            #expect(model.mixer.route(for: dia) == wired)
        }
    }

    @Test func withoutSpeakersOfItsOwnAnInstantAppPlaysWhereYouSentIt() throws {
        var settings = KodamaSettings()
        settings.ticks = ["airpods"]
        settings.appRoutes = ["Dia": "klipsch"]
        settings.instantApps = ["Dia"]
        let model = KodamaModel(previewOutputs: [PreviewData.klipsch, PreviewData.airPods], apps: PreviewData.apps, settings: settings, defaultOutputID: PreviewData.airPods.id)
        let dia = try app("Dia", in: model)
        #expect(model.mixer.route(for: dia) == PreviewData.klipsch && model.mixer.unlistedRoute(for: dia) == nil)
    }

    @Test func choosingASpeakerEndsInstant() throws {
        let model = PreviewData.model()
        let zoom = try app("Zoom", in: model)
        model.mixer.setInstant(true, for: zoom)
        #expect(model.mixer.route(for: zoom) == PreviewData.speakers)
        model.mixer.setRoute(PreviewData.klipsch, for: zoom)
        #expect(!model.mixer.isInstant(zoom))
        #expect(model.mixer.route(for: zoom) == PreviewData.klipsch)
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }
        model.mixer.setInstant(true, for: zoom)
        #expect(changes == [.engines] && model.mixer.route(for: zoom) == PreviewData.speakers)
        model.mixer.setInstant(false, for: zoom)
        #expect(model.mixer.route(for: zoom) == PreviewData.klipsch, "Back where it played before")
        model.mixer.setInstant(true, for: zoom)
        model.mixer.hide(zoom)
        #expect(!model.mixer.isInstant(zoom))
    }

    @Test func eachActionTellsTheAudioWhatChanged() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        let music = try app("Music", in: model)
        let zoom = try app("Zoom", in: model)
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }

        model.mixer.setSliderValue(0.3, for: dia, gestureStart: model.mixer.sliderValue(for: dia))
        #expect(changes == [.mix])
        changes = []
        model.mixer.setRoute(nil, for: zoom)
        model.mixer.setSliderValue(0.3, for: zoom, gestureStart: model.mixer.sliderValue(for: zoom))
        #expect(changes == [.engines, .engines])
        changes = []
        model.mixer.setRoute(PreviewData.klipsch, for: music)
        #expect(changes == [.engines])
        changes = []
        model.mixer.toggleMute(music)
        #expect(changes == [.engines])
        changes = []
        model.mixer.hide(zoom)
        #expect(changes == [.engines])
    }

    @Test func anAppStartingOrStoppingLeavesTheEnginesAlone() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }
        model.mixer.update(model.mixer.apps.map { app in
            var app = app
            app.isPlaying.toggle()
            return app
        })
        #expect(changes.isEmpty)
    }

    @Test func processesComingOrGoingRebuildTheEngines() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }
        let helper = AudioApp(id: "Dia", name: "Dia", bundleURL: nil, processes: [102, 103, 7], isPlaying: true)
        model.mixer.update(model.mixer.apps.map { $0.id == "Dia" ? helper : $0 })
        #expect(changes == [.engines])
        model.mixer.update(PreviewData.apps)
        #expect(changes == [.engines, .engines])
    }

    @Test func anAppThatStartsPlayingGetsItsRowAMomentLater() async throws {
        let model = PreviewData.model()
        let radio = AudioApp(id: "Radio", name: "Radio", bundleURL: nil, processes: [8], isPlaying: false)
        model.mixer.update(PreviewData.apps + [radio])
        model.mixer.setPlaying(true, for: "Radio")
        #expect(!model.mixer.visibleApps.contains { $0.id == "Radio" })
        let deadline = ContinuousClock.now + .seconds(10)
        while !model.mixer.visibleApps.contains(where: { $0.id == "Radio" }), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(model.mixer.visibleApps.contains { $0.id == "Radio" })
    }

    @Test func anAppLeftAtFullVolumeIsHandedBackToMacOS() async throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }
        model.mixer.setSliderValue(1, for: dia, gestureStart: model.mixer.sliderValue(for: dia))
        #expect(changes == [.mix])
        let deadline = ContinuousClock.now + .seconds(10)
        while model.mixer.adjustedApps.contains(dia), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(!model.mixer.adjustedApps.contains(dia))
        #expect(changes == [.mix, .engines])
    }
}
