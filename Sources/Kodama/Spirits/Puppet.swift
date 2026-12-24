import Foundation

/// A spirit you can play with: poke it and it jumps, pick it up and it swings from your hand,
/// let go and it falls, then hops back to its place. Lengths are in the units the spirits were
/// modelled in, from where it stands.
struct Puppet {
    enum Trick: CaseIterable {
        case hop, twirl, somersault
    }

    private static let gravity = 62.0
    /// The fastest it can be thrown.
    private static let topSpeed = 34.0
    /// How far it gets with one hop on its way back, and how long that takes.
    private static let stride = (length: 1.7, time: 0.2)
    /// How long it gathers itself after a fall.
    private static let daze = 0.35

    private(set) var x = 0.0
    private(set) var height = 0.0
    private(set) var velocity = (x: 0.0, y: 0.0)
    private(set) var squash = Spring(0, period: 0.34, bounce: 0.6)
    /// How far it swings to the side, in radians.
    private(set) var swing = Spring(0, period: 0.7, bounce: 0.75)
    /// How far it's turned head over heels, and around itself, in radians.
    private(set) var roll = 0.0
    private(set) var spin = 0.0
    private var rollSpeed = 0.0
    private var spinSpeed = 0.0
    /// Where your hand holds it.
    private var hand: (x: Double, height: Double)?
    private var rest = 0.0
    private var tricks = 0

    var isHeld: Bool {
        hand != nil
    }

    var isMoving: Bool {
        isHeld || x != 0 || height > 0 || velocity.y != 0
            || [squash, swing].contains { abs($0.value) > 0.002 || abs($0.velocity) > 0.02 }
    }

    /// Jumps on the spot, with another trick each time.
    /// - Parameter room: How high it can go.
    mutating func poke(room: Double) {
        guard !isHeld, height == 0 else {
            return
        }
        let trick = Trick.allCases[tricks % Trick.allCases.count]
        tricks += 1
        let speed = (2 * Self.gravity * max(min(trick == .hop ? 0.8 : 1.9, room), 0.3)).squareRoot()
        velocity.y = speed
        squash.velocity -= 2.4
        // Once around by the time it lands.
        let turning = 2 * .pi / (2 * speed / Self.gravity)
        spinSpeed = trick == .twirl ? turning : 0
        rollSpeed = trick == .somersault ? turning : 0
    }

    /// Follows your hand.
    mutating func hold(x: Double, height: Double) {
        hand = (x, max(height, 0))
        (roll, spin, rollSpeed, spinSpeed) = (0, 0, 0, 0)
    }

    mutating func letGo() {
        hand = nil
        swing.target = 0
        squash.target = 0
        velocity.x = min(max(velocity.x, -Self.topSpeed), Self.topSpeed)
        velocity.y = min(max(velocity.y, -Self.topSpeed), Self.topSpeed / 2)
        // Let go at rest on the floor, it still has to be off it to land.
        height = max(height, 0.001)
    }

    /// - Parameter reach: How far it can go to either side before it bounces off.
    /// - Returns: How hard it hit the floor after a fall, 0 to 1, or nil if it didn't.
    mutating func advance(by time: Double, within reach: ClosedRange<Double>) -> Double? {
        var impact: Double?
        let slice = time / 4
        for _ in 0..<4 {
            squash.step(slice)
            swing.step(slice)
            if let hand {
                follow(hand, slice, within: reach)
            } else if height > 0 || velocity.y > 0 {
                impact = fall(slice, within: reach) ?? impact
            } else if x != 0 {
                hopHome(slice)
            }
        }
        if !isMoving {
            goHome()
        }
        return impact
    }

    private mutating func follow(_ hand: (x: Double, height: Double), _ time: Double, within reach: ClosedRange<Double>) {
        // Quick enough to stay under the pointer, slow enough to be thrown.
        let pull = 1 - exp(-time * 38)
        let step = ((min(max(hand.x, reach.lowerBound), reach.upperBound) - x) * pull, (hand.height - height) * pull)
        x += step.0
        height += step.1
        let ease = 1 - exp(-time * 24)
        velocity.x += (step.0 / time - velocity.x) * ease
        velocity.y += (step.1 / time - velocity.y) * ease
        // Its foot trails behind.
        swing.target = 0.75 * tanh(velocity.x / 22)
        // Stretched by its own weight.
        squash.target = height > 0.1 ? -0.06 : 0
    }

    private mutating func fall(_ time: Double, within reach: ClosedRange<Double>) -> Double? {
        height += velocity.y * time
        velocity.y -= Self.gravity * time
        x += velocity.x * time
        if !reach.contains(x) {
            x = min(max(x, reach.lowerBound), reach.upperBound)
            velocity.x *= -0.55
            swing.velocity += velocity.x * 0.12
        }
        roll += rollSpeed * time
        spin += spinSpeed * time
        guard height <= 0, velocity.y < 0 else {
            return nil
        }
        let speed = -velocity.y
        let isStride = x != 0 && speed < Self.gravity * Self.stride.time / 2 + 0.5
        height = 0
        (roll, spin, rollSpeed, spinSpeed) = (0, 0, 0, 0)
        squash.velocity += 0.34 * min(speed, 20)
        velocity = (velocity.x * 0.35, speed > 16 ? speed * 0.3 : 0)
        if velocity.y == 0 {
            velocity.x = 0
            rest = isStride ? 0.05 : Self.daze
        }
        return speed > 9 ? min(speed / Self.topSpeed, 1) : nil
    }

    private mutating func hopHome(_ time: Double) {
        rest -= time
        guard rest <= 0 else {
            return
        }
        if abs(x) < 0.05 {
            x = 0
            return
        }
        let step = min(abs(x), Self.stride.length) * (x > 0 ? -1.0 : 1)
        velocity = (step / Self.stride.time, Self.gravity * Self.stride.time / 2)
        squash.velocity -= 1.4
        swing.velocity += step > 0 ? 0.6 : -0.6
    }

    /// Exactly back in its place, with the next trick still to come.
    private mutating func goHome() {
        let tricks = tricks
        self = Puppet()
        self.tricks = tricks
    }
}
