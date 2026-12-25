import Foundation
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SettingsTests {
    @Test func onlyAMacWithNothingSavedIsAFirstRun() throws {
        let suiteName = "KodamaTests.onlyAMacWithNothingSavedIsAFirstRun"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(SettingsStore(defaults: defaults).isFirstRun)
        KodamaSettings().save(to: defaults)
        #expect(!SettingsStore(defaults: defaults).isFirstRun)
    }

    @Test func theVolumesKodoSetCarryOver() throws {
        let saved = #"{"ticks":["display"],"kodoVolumes":{"display":0.2},"kodoMutes":["tv"]}"#
        let settings = try JSONDecoder().decode(KodamaSettings.self, from: Data(saved.utf8))
        #expect(settings.kodamaVolumes == ["display": 0.2])
        #expect(settings.kodamaMutes == ["tv"])
    }

    @Test func aLookFromAnotherVersionKeepsWhatItCan() throws {
        let saved = #"{"ticks":["speakers"],"looks":{"speakers":{"name":"Desk","wood":"pine","hat":"crown"}}}"#
        let settings = try JSONDecoder().decode(KodamaSettings.self, from: Data(saved.utf8))
        #expect(settings.ticks == ["speakers"] && settings.looks == ["speakers": Look(name: "Desk")])
    }

    @Test func everyLookAndLightHasItsPictures() {
        for light in Art.Light.allCases {
            #expect(Art.Picture.clearing(light, size: 1).url != nil, "\(light)")
        }
        for shape in SpiritShape.allCases {
            let woods = Look.Wood.allCases.map { Art.Picture.wood($0, of: shape, size: 1) }
            let ropes = Look.Rope.allCases.map { Art.Picture.rope($0, around: shape, size: 1) }
            let hats = Look.Hat.allCases.map { Art.Picture.hat($0, on: shape, size: 1) }
            for picture in woods + ropes + hats + [.warmSpirit(shape, size: 1)] {
                #expect(picture.url != nil, "\(picture.name)")
            }
        }
    }

    @Test func setupsYouHadTurnedOffDontComeBack() throws {
        let setups = #"[{"connected":["speakers"],"ticks":["speakers"],"volumes":{}}]"#
        let off = try JSONDecoder().decode(KodamaSettings.self, from: Data(#"{"setups":\#(setups),"remembersSetups":false}"#.utf8))
        #expect(off.setups.isEmpty)
        let on = try JSONDecoder().decode(KodamaSettings.self, from: Data(#"{"setups":\#(setups),"remembersSetups":true}"#.utf8))
        #expect(on.setups.count == 1)
    }

    @Test func aSavedNudgeCarriesOverAsACorrection() throws {
        let saved = #"{"groups":[{"name":"Desk","outputs":["klipsch","speakers"],"trims":{"klipsch":0.002},"drifts":{"klipsch":0.002,"speakers":0.001}}]}"#
        let settings = try JSONDecoder().decode(KodamaSettings.self, from: Data(saved.utf8))
        #expect(settings.alignments.first?.drifts == ["klipsch": 0.004, "speakers": 0.001])
    }

    @Test func aNudgeSavedBeforeGroupsCarriesOverAsACorrection() throws {
        let saved = #"{"selectedOutputs":["klipsch","speakers"],"trims":{"klipsch":0.001}}"#
        let settings = try JSONDecoder().decode(KodamaSettings.self, from: Data(saved.utf8))
        #expect(settings.alignments.first?.drifts == ["klipsch": 0.001])
    }

    @Test func anAlignmentSavedBeforeGroupsKeepsTheBuiltInSpeakersAsItsLead() throws {
        let saved = #"{"selectedOutputs":["BuiltInSpeakerDevice","klipsch"],"measurements":{"BuiltInSpeakerDevice":{"latency":0.27,"spread":0},"klipsch":{"latency":0.25,"spread":0}}}"#
        let settings = try JSONDecoder().decode(KodamaSettings.self, from: Data(saved.utf8))
        #expect(settings.alignments.first?.measuredLeadUID == "BuiltInSpeakerDevice")
    }

    @Test func aGroupsAlignmentCarriesOverToItsSetOfSpeakers() throws {
        let older = #"{"name":"Den","outputs":["klipsch","speakers"],"calibratedAt":1000,"drifts":{"klipsch":0.001}}"#
        let newer = #"{"name":"Living Room","outputs":["speakers","klipsch"],"calibratedAt":2000,"measurements":{"klipsch":{"latency":0.25,"spread":0.001,"strength":0.4}},"drifts":{"klipsch":0.002}}"#
        let alone = #"{"name":"Desk","outputs":["klipsch"],"drifts":{"klipsch":0.003}}"#
        let unaligned = #"{"name":"Kitchen","outputs":["klipsch","airpods"]}"#
        let saved = #"{"groups":[\#(older),\#(newer),\#(alone),\#(unaligned)]}"#
        let settings = try JSONDecoder().decode(KodamaSettings.self, from: Data(saved.utf8))
        #expect(settings.alignments.map(\.speakers) == [["klipsch", "speakers"]])
        #expect(settings.alignments.first?.drifts == ["klipsch": 0.002])
        #expect(settings.alignments.first?.measurements == ["klipsch": Measurement(latency: 0.25, spread: 0.001)])
    }

    @Test func syncOnWithAGroupCarriesOverAsTheTicks() throws {
        let active = UUID()
        let groups = #"[{"id":"\#(UUID())","name":"Desk","outputs":["klipsch"]},{"id":"\#(active)","name":"Living Room","outputs":["speakers","klipsch"]}]"#
        let on = try JSONDecoder().decode(KodamaSettings.self, from: Data(#"{"syncEnabled":true,"activeGroupID":"\#(active)","groups":\#(groups)}"#.utf8))
        #expect(on.ticks == ["speakers", "klipsch"])
        #expect(on.lastTogether == ["speakers", "klipsch"])
        let off = try JSONDecoder().decode(KodamaSettings.self, from: Data(#"{"syncEnabled":false,"activeGroupID":"\#(active)","groups":\#(groups)}"#.utf8))
        #expect(off.ticks.isEmpty)
        #expect(off.lastTogether == ["speakers", "klipsch"])
        let one = try JSONDecoder().decode(KodamaSettings.self, from: Data(#"{"syncEnabled":true,"groups":[{"id":"\#(UUID())","name":"Desk","outputs":["klipsch"]}]}"#.utf8))
        #expect(one.ticks == ["klipsch"])
        #expect(one.lastTogether.isEmpty)
        let beforeGroups = try JSONDecoder().decode(KodamaSettings.self, from: Data(#"{"syncEnabled":true,"selectedOutputs":["speakers","klipsch"]}"#.utf8))
        #expect(beforeGroups.ticks == ["speakers", "klipsch"])
    }

    @Test func aNewLaunchDropsWildAlignmentsAndUntouchedFullVolumes() throws {
        let suiteName = "KodamaTests.aNewLaunchDropsWildAlignmentsAndUntouchedFullVolumes"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var settings = KodamaSettings()
        var aligned = SpeakerSet(speakers: ["steady", "wild"])
        aligned.measurements = [
            "steady": Measurement(latency: 0.25, spread: KodamaSettings.trustedSpread),
            "wild": Measurement(latency: 0.25, spread: 0.02),
        ]
        settings.alignments = [aligned]
        settings.appVolumes = ["Untouched": 1, "Quiet": 0.4, "Muted": 1, "Routed": 1]
        settings.mutedApps = ["Muted"]
        settings.appRoutes = ["Routed": "klipsch"]
        settings.kodamaVolumes = ["untouched": 1, "quiet": 0.4, "muted": 1]
        settings.kodamaMutes = ["muted"]
        settings.save(to: defaults)
        let loaded = SettingsStore(defaults: defaults).settings
        #expect(Set(try #require(loaded.alignments.first).measurements.keys) == ["steady"])
        #expect(Set(loaded.appVolumes.keys) == ["Quiet", "Muted", "Routed"])
        #expect(loaded.kodamaVolumes == ["quiet": 0.4, "muted": 1])
        #expect(loaded.kodamaMutes == ["muted"])
    }

    @Test func anAppSavedAtZeroLoadsMutedAndOneSavedBoostedLoadsAtFullVolume() throws {
        var saved = KodamaSettings()
        saved.appVolumes = ["Silent": 0, "Quiet": 0.4, "Boosted": 1.6]
        let loaded = try JSONDecoder().decode(KodamaSettings.self, from: JSONEncoder().encode(saved))
        #expect(loaded.appVolumes == ["Quiet": 0.4])
        #expect(loaded.mutedApps == ["Silent"])
    }

    @Test func everySettingIsSaved() throws {
        var settings = KodamaSettings()
        settings.ticks = ["a"]
        settings.lastTogether = ["a", "b"]
        settings.speakerNames = ["a": "A"]
        settings.setups = [Setup(connected: ["a"], ticks: ["a"], volumes: ["a": 0.5])]
        settings.lastConnected = ["a"]
        settings.listensForSync = false
        settings.showsMusicSpeakers = true
        settings.showsRope = true
        settings.letsSpiritsOut = false
        settings.hearsApps = true
        settings.hasSeenOpening = true
        settings.alignments = [SpeakerSet(speakers: ["a", "b"])]
        settings.hiddenOutputs = ["c"]
        settings.looks = ["a": Look(name: "Mine", hat: .mushroom)]
        settings.appVolumes = ["Dia": 0.4]
        settings.mutedApps = ["Zoom"]
        settings.appRoutes = ["Dia": "a"]
        settings.instantApps = ["Klack"]
        settings.hiddenApps = ["Music"]
        settings.kodamaVolumes = ["a": 0.3]
        settings.kodamaMutes = ["b"]
        settings.skippedDriverVersion = "1"
        for (field, unset) in zip(Mirror(reflecting: settings).children, Mirror(reflecting: KodamaSettings()).children) {
            #expect("\(field.value)" != "\(unset.value)", "Set \(field.label ?? "it") here too")
        }
        #expect(try JSONDecoder().decode(KodamaSettings.self, from: JSONEncoder().encode(settings)) == settings)
    }

    @Test func aNewLaunchForgetsWhatWasSetForAHiddenApp() throws {
        var settings = KodamaSettings()
        settings.hiddenApps = ["Hidden"]
        settings.appVolumes = ["Hidden": 0.3, "Shown": 0.3]
        settings.mutedApps = ["Hidden", "Shown"]
        settings.appRoutes = ["Hidden": "klipsch", "Shown": "klipsch"]
        settings.instantApps = ["Hidden", "Shown"]
        settings.tidyForLaunch()
        #expect(Set(settings.appVolumes.keys) == ["Shown"])
        #expect(settings.mutedApps == ["Shown"])
        #expect(Set(settings.appRoutes.keys) == ["Shown"])
        #expect(settings.instantApps == ["Shown"])
    }

    @Test func changesAreWrittenOnceTheyHaveBeenStillForAMoment() async throws {
        let suiteName = "KodamaTests.changesAreWrittenOnceTheyHaveBeenStillForAMoment"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = SettingsStore(defaults: defaults)
        store.settings.skippedDriverVersion = "2"
        store.settings.ticks = ["klipsch"]
        #expect(KodamaSettings.load(from: defaults).skippedDriverVersion == nil)
        let deadline = ContinuousClock.now + .seconds(5)
        while KodamaSettings.load(from: defaults).skippedDriverVersion == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let saved = KodamaSettings.load(from: defaults)
        #expect(saved.skippedDriverVersion == "2")
        #expect(saved.ticks == ["klipsch"])
    }
}
