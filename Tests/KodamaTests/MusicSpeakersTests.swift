import Foundation
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MusicSpeakersTests {
    /// Music with a Mac, a HomePod, a Bluetooth speaker and a TV, that does what it's told.
    private actor FakeMusic {
        private(set) var speakers = [
            MusicSpeaker(id: "0", name: "MacBook Pro", kind: .computer, isSelected: true, volume: 40),
            MusicSpeaker(id: "A", name: "Bedroom", kind: .homePod, isSelected: false, volume: 30),
            MusicSpeaker(id: "B", name: "Klipsch KD-400", kind: .bluetooth, isSelected: false, volume: 30),
            MusicSpeaker(id: "C", name: "Living room", kind: .tv, isSelected: false, volume: 20),
        ]
        private(set) var changes: [MusicRemote.Change] = []
        private(set) var looks = 0
        private var failure: MusicRemote.Failure?
        private var isSlow = false
        private var slowLook: CheckedContinuation<Void, Never>?
        private(set) var refuses: Set<String>

        init(refuses: Set<String> = []) {
            self.refuses = refuses
        }

        var selected: Set<String> {
            Set(speakers.filter(\.isSelected).map(\.id))
        }

        /// Someone picks a speaker in Music itself.
        func pick(_ id: String) {
            speakers[speakers.firstIndex { $0.id == id }!].isSelected = true
        }

        func fail(_ failure: MusicRemote.Failure?) {
            self.failure = failure
        }

        /// Keeps the next look waiting until `answer`, with how things stood when it asked.
        func answerSlowly() {
            isSlow = true
        }

        var isAsked: Bool {
            slowLook != nil
        }

        func answer() {
            isSlow = false
            slowLook?.resume()
            slowLook = nil
        }

        func take(_ change: MusicRemote.Change?) async throws -> MusicRemote.Status {
            if let failure {
                throw failure
            }
            if let change {
                changes.append(change)
            } else {
                looks += 1
                let status = MusicRemote.Status(isPlaying: true, speakers: speakers)
                if isSlow {
                    await withCheckedContinuation { slowLook = $0 }
                }
                return status
            }
            switch change {
            case .select(let id, let isOn) where !refuses.contains(id):
                speakers[speakers.firstIndex { $0.id == id }!].isSelected = isOn
            case .volume(let id, let volume):
                speakers[speakers.firstIndex { $0.id == id }!].volume = volume
            default: break
            }
            return MusicRemote.Status(isPlaying: true, speakers: speakers)
        }
    }

    private func musicSpeakers(_ fake: FakeMusic, isOn: Bool = true, isRunning: Bool = true) -> MusicSpeakers {
        var settings = KodamaSettings()
        settings.showsMusicSpeakers = isOn
        return MusicSpeakers(store: SettingsStore(preview: settings), remote: MusicRemote(isRunning: { isRunning }, send: { try await fake.take($0) }))
    }

    private func speaker(_ name: String, in music: MusicSpeakers) throws -> MusicSpeaker {
        try #require(music.speakers.first { $0.name == name })
    }

    private func settle(_ music: MusicSpeakers) async throws {
        while music.isSending {
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test func listsOnlyTheSpeakersMusicReachesOverAirPlay() async {
        let music = musicSpeakers(FakeMusic())
        await music.look()
        #expect(music.speakers.map(\.name) == ["Bedroom", "Living room"])
        #expect(music.speakers.map(\.symbolName) == ["homepod.fill", "tv"])
        #expect(!music.isWaitingForMusic)
    }

    @Test func settingsListsThemByTheNameYouGaveThem() async throws {
        var settings = KodamaSettings()
        settings.showsMusicSpeakers = true
        let model = KodamaModel(previewOutputs: [PreviewData.speakers], apps: [], settings: settings, defaultOutputID: nil, music: PreviewData.music)
        await model.music.look()
        let bedroom = try #require(model.music.speakers.first { $0.name == "Bedroom" })
        model.store.settings.looks[bedroom.id] = Look(name: "Mine")
        #expect(model.knownSpeakers.first { $0.id == bedroom.id }?.name == "Mine")
    }

    @Test func asksNothingWhileOffOrWhileMusicIsClosed() async {
        for (isOn, isRunning) in [(false, true), (true, false)] {
            let fake = FakeMusic()
            let music = musicSpeakers(fake, isOn: isOn, isRunning: isRunning)
            await music.look()
            #expect(await fake.looks == 0)
            #expect(music.isWaitingForMusic == isOn)
        }
    }

    @Test func theSpeakersGoWhenMusicCloses() async throws {
        let fake = FakeMusic()
        let music = musicSpeakers(fake)
        await music.look()
        await fake.fail(.closed)
        music.toggle(try speaker("Bedroom", in: music))
        music.toggle(try speaker("Living room", in: music))
        try await settle(music)
        #expect(music.speakers.isEmpty)
        #expect(music.stubborn == nil)
        await fake.fail(nil)
        await music.look()
        music.toggle(try speaker("Bedroom", in: music))
        try await settle(music)
        #expect(await fake.selected == ["0", "A"], "What you asked for before it closed is over")
    }

    @Test func turningItOffDuringAChangeLeavesItOff() async throws {
        let music = musicSpeakers(FakeMusic())
        await music.look()
        music.toggle(try speaker("Bedroom", in: music))
        music.setOn(false)
        try await settle(music)
        #expect(music.speakers.isEmpty && !music.isPlaying)
    }

    @Test func aDenialShowsUntilYouAllowIt() async {
        let fake = FakeMusic()
        let music = musicSpeakers(fake)
        await fake.fail(.denied)
        await music.look()
        #expect(music.isDenied)
        await fake.fail(nil)
        await music.look()
        #expect(!music.isDenied)
    }

    @Test func aLookThatBeganBeforeAClickDoesNotUndoIt() async throws {
        let fake = FakeMusic()
        let music = musicSpeakers(fake)
        await music.look()
        await fake.answerSlowly()
        let slow = Task { await music.look() }
        while await !fake.isAsked {
            await Task.yield()
        }
        await music.look()
        #expect(await fake.looks == 2, "One look at a time")
        music.toggle(try speaker("Bedroom", in: music))
        try await settle(music)
        await fake.answer()
        await slow.value
        #expect(try speaker("Bedroom", in: music).isSelected)
    }

    @Test func theOpenPanelFindsThem() async throws {
        let fake = FakeMusic()
        var settings = PreviewData.settings
        settings.showsMusicSpeakers = true
        let model = KodamaModel(
            previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: [], settings: settings, defaultOutputID: PreviewData.speakers.id,
            music: MusicRemote(isRunning: { true }, send: { try await fake.take($0) }))
        model.setMenuOpen(true)
        defer { model.setMenuOpen(false) }
        while model.music.speakers.isEmpty {
            try await Task.sleep(for: .milliseconds(5))
        }
        model.music.toggle(try speaker("Bedroom", in: model.music))
        #expect(model.music.playsOnMac)
        model.playOnly(PreviewData.klipsch)
        try await settle(model.music)
        #expect(model.rooms.activeOutputs == [PreviewData.klipsch])
        #expect(await fake.selected == ["0"], "Only there means not on the HomePod either")
    }

    @Test func wakingASpeakerKeepsTheMacPlayingToo() async throws {
        let fake = FakeMusic()
        let music = musicSpeakers(fake)
        await music.look()
        music.toggle(try speaker("Bedroom", in: music))
        #expect(try speaker("Bedroom", in: music).isSelected, "It wakes right away")
        try await settle(music)
        #expect(await fake.selected == ["0", "A"])
    }

    @Test func theLastSpeakerOffHandsMusicBackToTheMac() async throws {
        let fake = FakeMusic()
        let music = musicSpeakers(fake)
        await music.look()
        music.playOnly(try speaker("Bedroom", in: music))
        try await settle(music)
        #expect(await fake.selected == ["A"])
        music.toggle(try speaker("Bedroom", in: music))
        try await settle(music)
        #expect(await fake.selected == ["0"])
        #expect(await fake.changes.suffix(2) == [.select(id: "0", true), .select(id: "A", false)], "Music is never left with none")
    }

    @Test func aSpeakerMusicRefusesGoesBackToSleepAndSaysSo() async throws {
        let fake = FakeMusic(refuses: ["A"])
        let music = musicSpeakers(fake)
        await music.look()
        music.toggle(try speaker("Bedroom", in: music))
        try await settle(music)
        #expect(try !speaker("Bedroom", in: music).isSelected)
        #expect(music.stubborn == "A")

        music.toggle(try speaker("Bedroom", in: music))
        music.toggle(try speaker("Bedroom", in: music))
        try await settle(music)
        #expect(music.stubborn == nil, "You took it back")

        music.toggle(try speaker("Bedroom", in: music))
        try await settle(music)
        await fake.pick("A")
        await music.look()
        #expect(music.stubborn == nil, "It plays there after all")
    }

    @Test func aDragSendsMusicOnlyWhereItEnded() async throws {
        let fake = FakeMusic()
        let music = musicSpeakers(fake)
        await music.look()
        for volume in 31...60 {
            music.setVolume(volume, for: try speaker("Bedroom", in: music), gestureStart: 30)
        }
        try await settle(music)
        #expect(await fake.changes == [.volume(id: "A", 60)])
        music.toggleMute(try speaker("Bedroom", in: music))
        music.toggleMute(try speaker("Bedroom", in: music))
        #expect(try speaker("Bedroom", in: music).volume == 60)
        music.setVolume(45, for: try speaker("Bedroom", in: music), gestureStart: 60)
        for volume in [20, 0] {
            music.setVolume(volume, for: try speaker("Bedroom", in: music), gestureStart: 45)
        }
        music.toggleMute(try speaker("Bedroom", in: music))
        #expect(try speaker("Bedroom", in: music).volume == 45, "Back to where the drag began")
        music.toggle(try speaker("Bedroom", in: music))
        music.changeVolume(of: try speaker("Bedroom", in: music), by: 0.05)
        #expect(try speaker("Bedroom", in: music).volume == 50)
    }

    @Test func readsWhatMusicSays() throws {
        let status = try MusicRemote.Status("playing\n0000\tcomputer\ttrue\t38\tMacBook Pro\n7E33\tHomePod\tfalse\t12\tBedroom\n51\tsomething new\tfalse\t5\tTab\there\n")
        #expect(status.isPlaying)
        #expect(status.speakers == [
            MusicSpeaker(id: "0000", name: "MacBook Pro", kind: .computer, isSelected: true, volume: 38),
            MusicSpeaker(id: "7E33", name: "Bedroom", kind: .homePod, isSelected: false, volume: 12),
            MusicSpeaker(id: "51", name: "Tab\there", kind: .unknown, isSelected: false, volume: 5),
        ])
        #expect(throws: MusicRemote.Failure.self) { try MusicRemote.Status("") }
        #expect(throws: MusicRemote.Failure.closed) { try MusicRemote.Status("closed\n") }
    }
}
