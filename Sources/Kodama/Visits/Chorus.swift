import Observation

/// You changed the volume: the spirits that are awake hang in from the top of the screen, each
/// over its own level, and pull back up once it's been still for a moment.
@MainActor
@Observable
final class Chorus {
    /// How loud a speaker is, 0 to 1.
    struct Level {
        let speaker: AudioDevice
        let volume: Double
        let isMuted: Bool
    }

    struct Singer: Identifiable {
        let id: String
        var spirit: StageActor
        var volume: Spring
        var isMuted: Bool
        /// Points for each unit its spirit was modelled in.
        let unit: Double

        /// How far down its head hangs, in points.
        var depth: Double {
            -spirit.height * unit
        }

        var pose: SpiritPose {
            var pose = spirit.pose
            pose.lids = isMuted ? 0.08 : pose.lids
            return pose
        }
    }

    private(set) var singers: [Singer]
    /// How far their levels have come up, 0 to 1.
    private(set) var presence = Spring(0, period: 0.32, bounce: 0)
    private(set) var isOver = false

    let isStill: Bool
    @ObservationIgnored private let menuBarHeight: Double
    @ObservationIgnored private var time = 0.0
    @ObservationIgnored private var leaves = Chorus.linger

    private static let linger = 1.4
    private static let exit = 0.4
    /// Seconds between one spirit coming out and the next.
    private static let stagger = 0.05

    /// - Parameters:
    ///   - menuBarHeight: How far the menu bar covers the top of the screen, in points.
    ///   - isStill: Whether they only fade in and out, for reduced motion.
    init(_ levels: [Level], menuBarHeight: Double, isStill: Bool) {
        self.menuBarHeight = menuBarHeight
        self.isStill = isStill
        singers = levels.map { level in
            let shape = level.speaker.spirit
            var spirit = StageActor(id: level.speaker.uid, name: level.speaker.name, shape: shape, home: 0, isOnStage: true)
            spirit.hang(from: 0)
            return Singer(
                id: level.speaker.uid, spirit: spirit, volume: Spring(level.volume, period: 0.25, bounce: 0), isMuted: level.isMuted,
                unit: Peek.height / shape.height)
        }
        presence.target = 1
        if isStill {
            for index in singers.indices {
                comeOut(index)
                for _ in 0..<120 {
                    singers[index].spirit.advance(by: 1 / 60)
                }
            }
        }
    }

    /// Takes the levels after another change, if it's still about the same speakers.
    func take(_ levels: [Level]) -> Bool {
        guard !isOver, levels.map(\.speaker.uid) == singers.map(\.id) else {
            return false
        }
        leaves = max(time, Self.stagger * Double(singers.count)) + Self.linger
        presence.target = 1
        for (index, level) in levels.enumerated() {
            let step = level.volume - singers[index].volume.target
            singers[index].volume.target = level.volume
            singers[index].isMuted = level.isMuted
            if !isStill, time > Self.stagger * Double(index) {
                comeOut(index)
                // As far for a slider's many small steps as for one press of a key.
                singers[index].spirit.tug(step == 0 ? 1.2 : -19 * Double(step))
            }
        }
        return true
    }

    /// - Parameter elapsed: Seconds since the last frame.
    func advance(by elapsed: Double) {
        let elapsed = min(elapsed, 1 / 20)
        let before = time
        time += elapsed
        for index in singers.indices {
            let cue = Self.stagger * Double(index)
            if !isStill, before <= cue, time > cue {
                comeOut(index)
            }
            if !isStill, before <= leaves, time > leaves {
                singers[index].spirit.duck()
            }
            for _ in 0..<4 {
                singers[index].volume.step(elapsed / 4)
            }
            singers[index].spirit.advance(by: elapsed)
        }
        if time > leaves {
            presence.target = 0
        }
        for _ in 0..<4 {
            presence.step(elapsed / 4)
        }
        isOver = time > leaves + Self.exit
    }

    private func comeOut(_ index: Int) {
        singers[index].spirit.peek(menuBarHeight / singers[index].unit + 0.35)
    }
}
