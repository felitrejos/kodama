import CoreGraphics
import Foundation

/// A value that springs towards its target, as a weight on a real spring would.
struct Spring {
    var value: Double
    var target: Double
    var velocity = 0.0
    let stiffness: Double
    let damping: Double

    /// - Parameters:
    ///   - period: How long one swing would take undamped, in seconds.
    ///   - bounce: 0 settles without passing its target, and closer to 1 swings longer.
    init(_ value: Double, period: Double, bounce: Double) {
        self.value = value
        target = value
        stiffness = pow(2 * .pi / period, 2)
        damping = 2 * (1 - bounce) * (2 * .pi / period)
    }

    mutating func step(_ time: Double) {
        velocity += ((target - value) * stiffness - velocity * damping) * time
        value += velocity * time
    }
}

/// One spirit in the opening. It moves by jumping and falling, and its body gives when it
/// lands. Lengths are in the units the spirits were modelled in, from the middle of the stage.
struct StageActor: Identifiable {
    private static let gravity = 62.0
    /// Jumps it takes from between the trees to its place.
    private static let steps = 6

    let id: String
    let name: String
    let shape: SpiritShape
    let home: Double

    /// Where it starts out, among the trees.
    private let origin: Double
    /// How far it has come from there, 0 to 1.
    private(set) var progress: Double
    private var stepsLeft = 0
    private(set) var height = 0.0
    private var climb = 0.0
    private var rest = 0.0
    /// How high the edge it hangs from is, until it lets go.
    private var ceiling: Double?
    /// How far it hangs out from there.
    private var reach = Spring(0, period: 0.6, bounce: 0.3)
    /// How far it's turned head over heels, in radians: half a turn while it hangs.
    private(set) var roll = 0.0
    private var rollSpeed = 0.0

    var squash = Spring(0, period: 0.34, bounce: 0.6)
    var lean = Spring(0, period: 0.8, bounce: 0.7)
    var turn = Spring(0, period: 0.42, bounce: 0.15)
    var tip = Spring(0, period: 0.42, bounce: 0.15)
    private var sinceBlink = 0.0
    private var nextBlink: Double
    private var randomness: UInt64

    /// - Parameter isOnStage: Whether it's in its place from the start.
    init(id: String, name: String, shape: SpiritShape, home: Double, isOnStage: Bool) {
        self.id = id
        self.name = name
        self.shape = shape
        self.home = home
        origin = home * 1.5 + (home < 0 ? -3 : 3)
        progress = isOnStage ? 1 : 0
        randomness = id.utf8.reduce(5381) { $0 &* 33 &+ UInt64($1) }
        nextBlink = 3
    }

    var x: Double {
        origin + (home - origin) * progress
    }

    /// How far from its place it is towards the trees, 1 to 0, slowing as it comes close as
    /// things do in perspective.
    var distance: Double {
        1 - progress
    }

    var isHome: Bool {
        progress >= 1
    }

    var pose: SpiritPose {
        let blink = sinceBlink > nextBlink ? abs(cos((sinceBlink - nextBlink) / Self.blinkTime * .pi)) : 1
        return SpiritPose(turn: turn.value, tip: tip.value, lids: max(blink, 0.08))
    }

    private static let blinkTime = 0.16

    mutating func come() {
        stepsLeft = Self.steps
    }

    /// Hangs upside down from an edge `ceiling` above the floor, still out of sight.
    mutating func hang(from ceiling: Double) {
        self.ceiling = ceiling
        height = ceiling
        roll = .pi
    }

    /// Comes out from the edge it hangs from until its eyes are `depth` below it, or as far as
    /// it can while its foot stays behind the edge.
    mutating func peek(_ depth: Double) {
        reach.target = min(depth + shape.crownToEyes, shape.height * 0.94)
    }

    mutating func duck() {
        reach.target = -0.2
    }

    /// Pulls on it while it hangs, down or up.
    mutating func tug(_ speed: Double) {
        reach.velocity += speed
    }

    /// Falls from the edge, turning upright on the way.
    mutating func letGo() {
        ceiling = nil
        // Upright a little before the ground, where its shadow comes to meet it.
        rollSpeed = roll / (0.85 * (2 * height / Self.gravity).squareRoot())
    }

    /// Jumps on the spot, `strength` 1 for a knock.
    mutating func hop(strength: Double = 1) {
        guard height == 0 else {
            return
        }
        climb = 9.6 * strength.squareRoot()
        squash.velocity -= 2.4 * strength
    }

    /// Turns to look at a point `x` across and `y` up, from its own foot.
    mutating func look(at point: (x: Double, y: Double)?) {
        guard let point else {
            turn.target = 0
            tip.target = 0
            return
        }
        // Upside down, its right is your left.
        let side = roll > .pi / 2 ? -1.0 : 1
        turn.target = side * 0.55 * tanh((point.x - x) / 5)
        tip.target = side * -0.3 * tanh((point.y - height - shape.height * 0.6) / 5)
    }

    mutating func advance(by time: Double) {
        let slice = time / 4
        for _ in 0..<4 {
            squash.step(slice)
            lean.step(slice)
            turn.step(slice)
            tip.step(slice)
            if let ceiling {
                reach.step(slice)
                height = ceiling - reach.value
            } else {
                fall(slice)
            }
        }
        sinceBlink += time
        if sinceBlink > nextBlink + Self.blinkTime {
            sinceBlink = 0
            nextBlink = 2 + 4 * random()
        }
    }

    private mutating func fall(_ time: Double) {
        if height > 0 || climb > 0 {
            height += climb * time
            climb -= Self.gravity * time
            roll = max(roll - rollSpeed * time, 0)
            if stepsLeft > 0 {
                progress = min(progress + time / (Double(Self.steps) * Self.stepTime), 1)
            }
            if height <= 0 {
                height = 0
                squash.velocity += 0.34 * min(-climb, 20)
                climb = 0
                rest = 0
                if stepsLeft > 0 {
                    stepsLeft -= 1
                    if stepsLeft == 0 {
                        progress = 1
                    }
                }
            }
        } else if stepsLeft > 0 {
            rest += time
            if rest > 0.05 {
                climb = Self.gravity * Self.stepTime / 2
                squash.velocity -= 1.6
                lean.velocity += home < origin ? -0.5 : 0.5
            }
        }
    }

    /// Seconds in the air for each jump on its way in.
    private static let stepTime = 0.24

    private mutating func random() -> Double {
        randomness ^= randomness << 13
        randomness ^= randomness >> 7
        randomness ^= randomness << 17
        return Double(randomness >> 11) / Double(1 << 53)
    }
}
