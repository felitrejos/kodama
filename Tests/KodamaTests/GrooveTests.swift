import Foundation
import KodamaCore
import Testing

struct GrooveTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test(arguments: [0.36, 0.5, 0.8]) func aSpiritReachesEachSideOnABeat(period: Double) {
        let groove = Groove.following(period: period, beat: start)
        let sides = period < 0.42 ? 2.0 : 1
        #expect(abs(groove.pose(at: start, lag: 0).sway - 1) < 1e-6)
        #expect(abs(groove.pose(at: start + sides * period, lag: 0).sway + 1) < 1e-6)
        #expect(abs(groove.pose(at: start + sides * period / 2, lag: 0).sway) < 1e-6, "Upright halfway")
        #expect(groove.pose(at: start + period * 1.1, lag: 0).dip > 4 * groove.pose(at: start + period * 1.9, lag: 0).dip, "It lands on the beat")
    }

    @Test func aNewBeatNeverMakesItJump() {
        var dance = Dance()
        var last = dance.pose(at: start, lag: 0)
        var steps: [Double] = []
        for frame in 1...240 {
            let time = start + Double(frame) / 60
            if frame == 60 {
                dance.turn(to: .following(period: 0.5, beat: start + 0.13), at: time)
            } else if frame == 180 {
                dance.turn(to: .idle, at: time)
            }
            let pose = dance.pose(at: time, lag: 0)
            steps.append(abs(pose.sway - last.sway))
            last = pose
        }
        #expect(steps.max()! < 0.16, "No further between frames than the beat itself takes it")
        #expect(steps[90...150].max()! > 0.09, "It follows the beat")
    }

    /// The beat is found again every second, counted from whichever one was heard last.
    @Test(arguments: [0.345, 0.4, 0.4286, 0.4688, 0.5, 0.6, 0.6667, 0.7143, 0.9]) func hearingTheSameBeatAgainKeepsItRocking(period: Double) {
        var dance = Dance()
        var sides: [Double] = []
        var next = 0
        for frame in 0..<1_200 {
            let time = start + Double(frame) / 60
            if frame.isMultiple(of: 60) {
                let beats = (time.timeIntervalSince(start) / period).rounded(.down)
                dance.turn(to: .following(period: period, beat: start + beats * period), at: time)
            }
            while start + Double(next) * period <= time {
                let pose = dance.pose(at: start + Double(next) * period, lag: 0)
                if frame > 60 {
                    sides.append(pose.sway)
                }
                next += 1
            }
        }
        let far = sides.filter { abs($0) > 0.95 }
        #expect(far.count >= (period < 0.42 ? sides.count / 2 : sides.count))
        #expect(zip(far, far.dropFirst()).allSatisfy { $0 * $1 < 0 }, "One side, then the other")
    }

    @Test func aTempoOnTheEdgeDoesntKeepSwitchingHowOftenItRocks() {
        var dance = Dance()
        let periods = [0.4205, 0.4195, 0.4202, 0.4196, 0.4203]
        for (second, period) in periods.enumerated() {
            dance.turn(to: .following(period: period, beat: start + Double(second)), at: start + Double(second))
            for step in 0..<5 {
                let time = start + Double(second) + 0.7 + Double(step) * 0.08
                #expect(abs(dance.pose(at: time, lag: 0).sway - dance.pose(at: time + 2 * period, lag: 0).sway) < 0.01, "There and back in two beats, as before")
            }
        }
    }

    @MainActor
    @Test func whatIsHeardShowsThatMacOSAllowsIt() {
        let model = PreviewData.model()
        var tracker = BeatTracker(sampleRate: 48_000)
        model.beats.hear((samples: [0, 0], time: 1), with: &tracker)
        #expect(!model.store.settings.hearsApps, "Silence says nothing")
        model.beats.hear((samples: [0, 0.2], time: 1), with: &tracker)
        #expect(model.store.settings.hearsApps)
    }

    /// Listening beside what plays could bring up macOS's question, and keeps the speaker awake.
    @MainActor
    @Test(.timeLimit(.minutes(1)), arguments: [(true, true), (false, true), (true, false)])
    func itOverhearsOnlyWhatPlaysAndOnlyOnceAllowed(isAllowed: Bool, isPlaying: Bool) async throws {
        var settings = KodamaSettings()
        settings.hearsApps = isAllowed
        let app = AudioApp(id: "Dia", name: "Dia", bundleURL: nil, processes: [7], isPlaying: isPlaying)
        let model = KodamaModel(previewOutputs: [PreviewData.speakers], apps: [app], settings: settings, defaultOutputID: PreviewData.speakers.id)
        struct Refused: Error {}
        var asked: [AudioDevice] = []
        let listener = BeatListener(store: model.store, devices: model.devices, rooms: model.rooms, mixer: model.mixer, engines: model.engines) { output in
            asked.append(output)
            throw Refused()
        }
        listener.setListens(true)
        try await Task.sleep(for: .milliseconds(200))
        listener.setListens(false)
        #expect(asked == (isAllowed && isPlaying ? [PreviewData.speakers] : []))
        #expect(SystemAudioTap.overhearing(allBut: []).muteBehavior == .unmuted, "What it overhears still plays")
    }

    @Test func unalignedSpeakersRockApart() {
        let groove = Groove.following(period: 0.5, beat: start)
        #expect(abs(groove.pose(at: start, lag: 0.5).sway + 1) < 1e-6, "Half a rock behind is the other side")
    }
}
