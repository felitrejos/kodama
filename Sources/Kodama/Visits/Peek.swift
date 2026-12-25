import Observation

/// A speaker connected: its spirit hangs in from the top of the screen, looks around, drops
/// onto its name and hops into the menu bar.
@MainActor
@Observable
final class Peek {
    enum Step {
        case peeking, falling, standing, leaving, over
    }

    private(set) var step = Step.peeking
    private(set) var spirit: StageActor
    /// How far its name has come up, 0 to 1, and how far it sinks under its weight.
    private(set) var tag = Spring(0, period: 0.4, bounce: 0)
    private(set) var dip = Spring(0, period: 0.42, bounce: 0.55)
    /// How long it has been on its way to the menu bar, 0 to 1.
    private(set) var flight: Double?

    /// Points for each unit the spirits were modelled in, so every one is as tall and its eyes
    /// clear the menu bar.
    let unit: Double
    /// How high the top of the screen is above its name, in the spirits' units.
    let ceiling: Double
    @ObservationIgnored private let isStill: Bool
    @ObservationIgnored private var time = 0.0
    @ObservationIgnored private var cues: [(time: Double, action: () -> Void)] = []
    @ObservationIgnored private var glance: (x: Double, y: Double)?

    /// Room between the menu bar and its head once it stands.
    private static let headroom = 0.8
    private static let flightTime = 0.5
    /// How tall a spirit is, in points.
    private static let height = 108.0

    /// - Parameters:
    ///   - menuBarHeight: How far the menu bar covers the top of the screen, in points.
    ///   - isStill: Whether it only fades in and out, for reduced motion.
    init(id: String, name: String, shape: SpiritShape, menuBarHeight: Double, isStill: Bool) {
        unit = Self.height / shape.height
        let brim = menuBarHeight / unit
        spirit = StageActor(id: id, name: name, shape: shape, home: 0, isOnStage: true)
        ceiling = brim + shape.height + Self.headroom
        self.isStill = isStill
        guard !isStill else {
            step = .standing
            tag.target = 1
            after(2.6) { [self] in
                step = .leaving
                tag.target = 0
            }
            after(3.2) { [self] in step = .over }
            return
        }
        spirit.hang(from: ceiling)
        glance = (-7, 0)
        after(0.1) { [self] in spirit.peek(brim + 0.35) }
        after(0.75) { [self] in glance = (7, 0) }
        after(1.25) { [self] in
            glance = nil
            tag.target = 1
        }
        after(1.65) { [self] in
            step = .falling
            spirit.letGo()
        }
    }

    /// - Parameter elapsed: Seconds since the last frame.
    func advance(by elapsed: Double) {
        // After a stall, pick up where it was instead of leaping ahead.
        let elapsed = min(elapsed, 1 / 20)
        time += elapsed
        let due = cues.filter { $0.time <= time }
        cues.removeAll { $0.time <= time }
        due.forEach { $0.action() }

        let slice = elapsed / 4
        for _ in 0..<4 {
            tag.step(slice)
            dip.step(slice)
        }
        if let flight {
            self.flight = min(flight + elapsed / Self.flightTime, 1)
        }
        spirit.look(at: glance)
        spirit.advance(by: elapsed)
        if step == .falling, spirit.height == 0 {
            land()
        }
    }

    var opacity: Double {
        isStill ? tag.value : 1
    }

    private func land() {
        step = .standing
        dip.velocity = 5
        after(1.5) { [self] in
            spirit.hop(strength: 0.15)
            dip.velocity = 2
        }
        after(1.75) { [self] in
            step = .leaving
            tag.target = 0
            flight = 0
        }
        after(1.75 + Self.flightTime) { [self] in step = .over }
    }

    private func after(_ delay: Double, _ action: @escaping () -> Void) {
        cues.append((time + delay, action))
    }
}
