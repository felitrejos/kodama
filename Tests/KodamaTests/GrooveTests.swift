import Foundation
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

    @Test func unalignedSpeakersRockApart() {
        let groove = Groove.following(period: 0.5, beat: start)
        #expect(abs(groove.pose(at: start, lag: 0.5).sway + 1) < 1e-6, "Half a rock behind is the other side")
    }
}
