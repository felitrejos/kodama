import CoreAudio
import Foundation
import KodamaCore
import Testing

struct GrooveTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func followed(_ groove: Groove) -> Dance {
        var dance = Dance()
        dance.turn(to: groove, at: start)
        return dance
    }

    @Test(arguments: [(0.36, 0.2), (0.5, 0.2), (0.5, 0.9), (0.8, 0.9)]) func aSpiritLandsOnTheBeat(period: Double, energy: Double) {
        let dance = followed(.following(period: period, beat: start, energy: energy))
        let beat = dance.groove.secondsPerBeat
        #expect(beat == (period < 0.42 ? 2 * period : period), "Every beat would be a jitter in fast music")
        let first = dance.groove.beats(at: start + 2).rounded(.up)
        for count in 0..<40 {
            let time = dance.groove.beat + (first + Double(count)) * beat
            #expect(abs((time.timeIntervalSince(start) / period).remainder(dividingBy: 1)) < 0.001, "On a beat you hear")
            #expect(dance.pose(at: time, lag: 0).hop < 0.01, "On the ground on beat \(count)")
            #expect(dance.pose(at: time + 0.1 * beat, lag: 0).dip > dance.pose(at: time + 0.9 * beat, lag: 0).dip)
        }
    }

    @Test func livelySongsAreDancedToOffTheGround() {
        func highest(energy: Double) -> Double {
            let dance = followed(.following(period: 0.5, beat: start, energy: energy))
            return (60..<1_200).map { dance.pose(at: start + Double($0) / 60, lag: 0).hop }.max()!
        }
        #expect(highest(energy: 0.9) > 2 * highest(energy: 0.1))
    }

    @Test func withoutABeatNothingLands() {
        for groove in [Groove.resting, .free] {
            let poses = (0..<600).map { groove.pose(at: start + Double($0) / 60, lag: 0) }
            #expect(poses.allSatisfy { $0.hop == 0 && $0.dip == 0 })
            #expect(poses.map(\.sway).max()! > 2)
        }
    }

    /// Through every step, and as the beat, the song and the tempo change.
    @Test func itNeverJumps() {
        var dance = Dance()
        var last = dance.pose(at: start, lag: 0)
        for frame in 1...3_000 {
            let time = start + Double(frame) / 60
            switch frame {
            case 60: dance.turn(to: .free, at: time)
            case 300: dance.turn(to: .following(period: 0.5, beat: start + 0.13, energy: 0.2), at: time)
            case 1_200: dance.turn(to: .following(period: 0.47, beat: start + 0.3, energy: 0.8), at: time)
            case 2_800: dance.turn(to: .resting, at: time)
            default: break
            }
            let pose = dance.pose(at: time, lag: 0)
            #expect(abs(pose.sway - last.sway) < 3 && abs(pose.shift - last.shift) < 0.08 && abs(pose.hop - last.hop) < 0.25, "Frame \(frame)")
            last = pose
        }
    }

    /// The beat is heard a little early or late each time, also as a spin ends.
    @Test func aSpinNeverFlashesTheFace() {
        var dance = followed(.following(period: 0.4286, beat: start, energy: 0.9))
        var last = dance.pose(at: start, lag: 0)
        for frame in 1...7_200 {
            let time = start + Double(frame) / 60
            if frame % 60 == 0 {
                let off = [0.01, -0.01, 0.006, -0.008][frame / 60 % 4]
                dance.turn(to: .following(period: 0.4286, beat: start + (Double(frame) / 60 / 0.4286).rounded(.down) * 0.4286 + off, energy: 0.9), at: time)
            }
            let pose = dance.pose(at: time, lag: 0)
            #expect(abs((pose.turn - last.turn).remainder(dividingBy: 2 * .pi)) < 0.6, "Frame \(frame)")
            last = pose
        }
    }

    @Test(arguments: [
        (Groove.free, Groove.following(period: 0.5, beat: Date(timeIntervalSinceReferenceDate: 800_000_000), energy: 0.9)),
        (.following(period: 0.5, beat: Date(timeIntervalSinceReferenceDate: 800_000_000), energy: 0.9), .resting),
        (.following(period: 0.5, beat: Date(timeIntervalSinceReferenceDate: 800_000_000), energy: 0.9), .following(period: 0.5, beat: Date(timeIntervalSinceReferenceDate: 800_000_000.25), energy: 0.9)),
        (.following(period: 0.5, beat: Date(timeIntervalSinceReferenceDate: 800_000_000), energy: 0.9), .following(period: 0.62, beat: Date(timeIntervalSinceReferenceDate: 800_000_000), energy: 0.9)),
    ])
    func aChangeDuringASpinNeverFlashesTheFace(from old: Groove, to new: Groove) {
        for moment in stride(from: 4.0, to: 24, by: 0.05) {
            var dance = followed(old)
            var last = dance.pose(at: start + moment - 1.0 / 60, lag: 0)
            dance.turn(to: new, at: start + moment)
            let furthest = (0..<60).map { frame in
                let pose = dance.pose(at: start + moment + Double(frame) / 60, lag: 0)
                defer { last = pose }
                return abs((pose.turn - last.turn).remainder(dividingBy: 2 * .pi))
            }.max()!
            #expect(furthest < 0.6, "Changing after \(moment) s")
        }
    }

    @Test func aSpeakerThatIsntAlignedDancesBehind() {
        let dance = followed(.following(period: 0.5, beat: start, energy: 0.9))
        for step in 0..<40 {
            let time = start + 4 + Double(step) / 7
            #expect(abs(dance.pose(at: time, lag: 0.46).sway - dance.pose(at: time - 0.23, lag: 0).sway) < 0.001)
        }
    }

    /// The beat is found again every second, counted from whichever one was heard last.
    @Test(arguments: [0.345, 0.4286, 0.5, 0.6667, 0.9]) func hearingTheSameBeatAgainDancesOn(period: Double) {
        let steady = followed(.following(period: period, beat: start, energy: 0.8))
        var again = steady
        for second in 1...20 {
            let time = start + Double(second)
            let beats = (Double(second) / period).rounded(.down)
            again.turn(to: .following(period: period, beat: start + beats * period, energy: 0.8), at: time)
            for step in 0..<10 {
                let moment = time + Double(step) / 10
                #expect(abs(again.pose(at: moment, lag: 0).sway - steady.pose(at: moment, lag: 0).sway) < 0.05)
            }
        }
    }

    @Test func aSongOnTheEdgeDoesntKeepChangingTheDance() {
        var dance = Dance()
        for (second, near) in [(0.4205, 0.41), (0.4195, 0.39), (0.4202, 0.41), (0.4196, 0.38)].enumerated() {
            dance.turn(to: .following(period: near.0, beat: start + Double(second), energy: near.1), at: start + Double(second))
            #expect(dance.groove.secondsPerBeat < 0.43 && dance.groove.song?.isLively == true)
        }
    }

    @MainActor
    @Test func aSpiritJoinsInAndFallsBehindWithoutJumping() {
        let dance = followed(.following(period: 0.5, beat: start, energy: 0.9))
        for moment in stride(from: 2.0, to: 18, by: 0.07) {
            let performer = Performer()
            var last = Groove.Pose()
            for frame in 0..<120 {
                let time = start + moment + Double(frame) / 60
                let lag = (3..<50).contains(frame) ? 0.92 : 0
                let pose = performer.dance(to: dance, at: time, lag: lag, place: 1, colors: [])
                #expect(abs(pose.sway - last.sway) < 3 && abs(pose.shift - last.shift) < 0.1 && abs(pose.hop - last.hop) < 0.35, "Frame \(frame) from \(moment)")
                #expect(abs((pose.turn - last.turn).remainder(dividingBy: 2 * .pi)) < 0.8, "Frame \(frame) from \(moment)")
                last = pose
            }
            #expect(last == dance.pose(at: start + moment + 119.0 / 60, lag: 0))
        }
    }

    @MainActor
    @Test func neighboursTakeTurnsSendingNotesUp() {
        let dance = followed(.following(period: 0.5, beat: start, energy: 0.5))
        let row = [Performer(), Performer()]
        for frame in 0..<600 {
            for (place, performer) in row.enumerated() {
                _ = performer.dance(to: dance, at: start + Double(frame) / 60, lag: 0, place: place, colors: [])
            }
        }
        for performer in row {
            #expect((2...3).contains(performer.notes.count))
            #expect(performer.notes.map(\.count) == performer.notes.indices.map { performer.notes[0].count + $0 }, "Every color gets its turn")
        }
        #expect(Set(row[0].notes.map(\.id)).isDisjoint(with: row[1].notes.map(\.id)))
    }

    /// Whatever changes: the beat, the tempo, how far behind it is, its place, the cover, the song.
    @MainActor
    @Test func aNoteInTheAirFloatsOnInItsColor() {
        let red = AlbumColor(hue: 0, saturation: 1, brightness: 1), blue = AlbumColor(hue: 0.6, saturation: 1, brightness: 1)
        var dance = followed(.free)
        let performer = Performer()
        var last: [MusicNote] = []
        for frame in 1...1_500 {
            let time = start + Double(frame) / 60
            switch frame {
            case 200: dance.turn(to: .following(period: 0.5, beat: start + 0.13, energy: 0.2), at: time)
            case 500: dance.turn(to: .following(period: 0.7, beat: start + 0.3, energy: 0.8), at: time)
            case 530: dance.turn(to: .following(period: 0.36, beat: start + 0.1, energy: 0.8), at: time)
            case 1_200: dance.turn(to: .resting, at: time)
            default: break
            }
            _ = performer.dance(
                to: dance, at: time, lag: frame < 700 ? 0 : 0.46, place: frame < 800 ? 1 : 2, colors: frame < 900 ? [red] : frame < 1_000 ? [] : [blue])
            let notes = performer.notes
            for old in last where old.rise < 0.98 {
                let new = notes.first { $0.id == old.id }
                #expect(new.map { abs($0.rise - old.rise - 1 / 60 / 2.4) < 0.0001 && $0.color == old.color } == true, "Frame \(frame)")
            }
            #expect(notes.allSatisfy { note in note.rise == 0 || last.contains { $0.id == note.id } }, "New ones leave from the head")
            last = notes
        }
        #expect(last.isEmpty, "None without a song")
    }

    @MainActor
    @Test func theDanceLandsOnTheBeatThatWasHeard() async {
        let model = KodamaModel(
            previewOutputs: [PreviewData.speakers], apps: [AudioApp(id: Player.spotify.rawValue, name: "Spotify", bundleURL: nil, processes: [7], isPlaying: true)],
            settings: KodamaSettings(), defaultOutputID: PreviewData.speakers.id, songs: SongRemote(ask: { _ in "song" }, colors: { _ in [] }))
        await model.nowPlaying.look(at: [.spotify])
        let heard = Double(AudioConvertHostTimeToNanos(AudioGetCurrentHostTime())) / 1e9 - 0.2
        model.beats.dance(to: Beat(period: 0.5, time: heard, energy: 0.9), at: start)
        let groove = model.beats.onMac.groove
        let since = groove.beats(at: start).truncatingRemainder(dividingBy: 1)
        #expect(abs(since - 0.4) < 0.05, "A fifth of a second ago is 0.4 beats, not \(since)")
        #expect(groove.song?.energy == 0.9 && groove.song?.isLively == true)
    }

    /// Listening beside what plays keeps the speaker awake, so it's only to a song on the Mac.
    @MainActor
    @Test(.timeLimit(.minutes(1)), arguments: [("com.spotify.client", false, true), ("com.apple.Music", true, true), ("com.apple.Music", false, false), ("Klack", false, false)])
    func itOverhearsOnlyASongOnTheMac(app: String, isOverAirPlay: Bool, listens: Bool) async throws {
        var settings = KodamaSettings()
        settings.showsMusicSpeakers = true
        let playing = AudioApp(id: app, name: app, bundleURL: nil, processes: [7], isPlaying: app != "com.apple.Music")
        let model = KodamaModel(
            previewOutputs: [PreviewData.speakers], apps: [playing], settings: settings, defaultOutputID: PreviewData.speakers.id,
            music: isOverAirPlay ? PreviewData.music : .closed, songs: SongRemote(ask: { $0.rawValue == app ? "song" : nil }, colors: { _ in [] }))
        await model.music.look()
        await model.nowPlaying.look(at: Player.allCases)
        struct Refused: Error {}
        var asked: [AudioDevice] = []
        let listener = BeatListener(
            devices: model.devices, rooms: model.rooms, mixer: model.mixer, music: model.music, nowPlaying: model.nowPlaying, engines: model.engines
        ) { output in
            asked.append(output)
            throw Refused()
        }
        listener.setListens(true)
        try await Task.sleep(for: .milliseconds(200))
        #expect((listener.onMac.groove.song != nil) == listens)
        #expect((listener.onAirPlay.groove.song != nil) == isOverAirPlay)
        listener.setListens(false)
        #expect(asked == (listens ? [PreviewData.speakers] : []))
        #expect(SystemAudioTap.overhearing(allBut: []).muteBehavior == .unmuted, "What it overhears still plays")
    }
}
