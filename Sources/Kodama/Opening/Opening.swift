import KodamaCore
import Observation
import QuartzCore
import Sprue

/// The story Kodama opens with. Your Mac's spirit peeks over the top of the screen, slips and
/// drops in, and the forest rolls in around it. A knock calls your other speakers out from
/// between the trees; the next one comes back as an echo; Kodama listens to each and lines
/// them up; and the last knock lands as one sound.
@MainActor
@Observable
final class Opening {
    enum Step {
        case peeking, falling, landed, alone, gathering, gathered, echoing, echoed, listening, linedUp, together, leaving, over
    }

    private(set) var step = Step.peeking
    private(set) var actors: [StageActor]
    /// How late each speaker was heard after the first, in seconds, by UID.
    private(set) var lateness: [String: Double] = [:]
    /// How far the forest has rolled in, 0 to 1.
    private(set) var arrival = 0.0
    /// How far the warm light has come up, and the title with it, 0 to 1.
    private(set) var warmth = Spring(0, period: 2.4, bounce: 0)
    /// The spirit leaving for the menu bar: how long it has been in the air, 0 to 1.
    private(set) var flight: Double?

    @ObservationIgnored var pointer: (x: Double, y: Double)?
    /// Told when the smallest spirit has landed in the menu bar, or you left for another app.
    @ObservationIgnored var ended: () -> Void = {}
    @ObservationIgnored private let sound: any OpeningSound
    @ObservationIgnored private let outputs: [AudioDevice]
    @ObservationIgnored private var time = 0.0
    @ObservationIgnored private var cues: [(time: Double, action: () -> Void)] = []
    @ObservationIgnored private var listening: Task<Void, Never>?
    /// Where the first one looks while it peeks, or nil for your pointer.
    @ObservationIgnored private var glance: (x: Double, y: Double)?
    /// The one everybody watches.
    @ObservationIgnored private var watched: String?

    /// How much later than the one before it each speaker answers in the echo. The real gaps
    /// are too short to see.
    private static let echoGap = 0.17
    static let flightTime = 0.85
    private static let arrivalTime = 1.5
    private static let spacing = 0.7

    /// Who comes on stage: the Mac's own speakers first, or the ones it plays through if it has
    /// none listed, and up to five others.
    static func cast(from devices: Devices) -> [AudioDevice] {
        let listed = devices.listedOutputs
        guard let first = listed.first(where: { $0.transport == .builtIn }) ?? listed.first(where: { $0.id == devices.defaultOutputID }) ?? listed.first else {
            return []
        }
        return [first] + listed.filter { $0 != first }.prefix(5)
    }

    /// - Parameter outputs: The Mac's own speakers first, then the ones that come out.
    init(outputs: [AudioDevice], sound: any OpeningSound) {
        self.outputs = outputs
        self.sound = sound
        // The first stands in the middle, the others on either side of it in turn.
        var order: [AudioDevice] = []
        for (index, output) in outputs.enumerated() {
            index.isMultiple(of: 2) ? order.append(output) : order.insert(output, at: 0)
        }
        let row = SpiritRow(order.map(\.spirit), width: .infinity, unit: 1, spacing: Self.spacing, centeredOn: order.firstIndex(of: outputs[0]))
        let homes = Dictionary(uniqueKeysWithValues: zip(order.map(\.uid), row.centers.map(Double.init)))
        actors = outputs.enumerated().map { index, output in
            StageActor(id: output.uid, name: output.name, shape: output.spirit, home: homes[output.uid]!, isOnStage: index == 0)
        }
    }

    /// How far to each side the spirits reach.
    var reach: Double {
        actors.map { abs($0.home) + $0.shape.width / 2 }.max() ?? 1
    }

    /// The one that moves into the menu bar.
    var traveller: StageActor {
        actors.min { $0.shape.height < $1.shape.height }!
    }

    var canKnock: Bool {
        [.alone, .gathered, .linedUp].contains(step)
    }

    // MARK: - What you do

    func knock(on id: String) {
        if step == .peeking {
            return slip()
        }
        guard canKnock, let struck = actors.firstIndex(where: { $0.id == id }) else {
            return
        }
        Trackpad.tap()
        actors[struck].lean.velocity += (pointer.map { $0.x > actors[struck].x } ?? false) ? -1.1 : 1.1
        switch step {
        case .alone:
            callTheOthers()
        case .gathered:
            echo(from: struck)
        default:
            landTogether()
        }
    }

    func lineUp() {
        guard step == .echoed else {
            return
        }
        step = .listening
        listening = Task { [weak self, sound] in
            let arrivals = await sound.listen { output in
                self?.watched = output.uid
                self?.hop(output.uid, strength: 0.35)
            }
            if !Task.isCancelled {
                self?.heard(arrivals)
            }
        }
    }

    /// Ends the story wherever it is.
    func stop() {
        guard step != .over else {
            return
        }
        finish()
    }

    // MARK: - The story

    /// - Parameters:
    ///   - ceiling: How high the top of the screen is above the floor, in the spirits' units.
    ///   - brim: How far the menu bar covers it.
    func begin(ceiling: Double, brim: Double) {
        actors[0].hang(from: ceiling)
        glance = (-9, ceiling * 0.6)
        after(0.6) { [self] in actors[0].peek(brim + 0.15) }
        after(1.4) { [self] in glance = (9, ceiling * 0.6) }
        after(2.1) { [self] in glance = nil }
        after(2.8) { [self] in actors[0].duck() }
        after(3.3) { [self] in
            actors[0].peek(brim + 1.1)
            actors[0].lean.velocity += 9
        }
        after(4.1) { [self] in slip() }
    }

    private func slip() {
        step = .falling
        cues = []
        glance = nil
        actors[0].letGo()
    }

    private func land() {
        step = .landed
        sound.knock(on: outputs[0])
        Trackpad.tap()
        after(0.75) { [self] in hop(actors[0].id, strength: 0.3) }
        after(1.2) { [self] in step = .alone }
    }

    private func callTheOthers() {
        sound.knock(on: outputs[0])
        actors[0].hop()
        guard outputs.count > 1 else {
            // With nothing to line up, one knock is the whole story.
            step = .together
            warmth.target = 1
            after(2.6) { [self] in leave() }
            return
        }
        step = .gathering
        for index in actors.indices.dropFirst() {
            after(0.7 + 0.28 * Double(index - 1)) { [self] in actors[index].come() }
        }
    }

    private func heard(_ arrivals: [String: Double]) {
        watched = nil
        let first = arrivals.values.min() ?? 0
        lateness = arrivals.mapValues { $0 - first }
        step = .linedUp
    }

    private func echo(from struck: Int) {
        step = .echoing
        let order = [outputs[struck]] + outputs.filter { $0 != outputs[struck] }
        let waits = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1.uid, Double($0) * Self.echoGap) })
        let latency = sound.knockOnAll(heardAt: waits)
        for (uid, wait) in waits {
            after(latency + wait) { [self] in
                watched = uid
                hop(uid)
            }
        }
        after(latency + Double(order.count) * Self.echoGap + 0.7) { [self] in
            watched = nil
            // With nothing to measure, what the speakers say of themselves lines them up.
            step = sound.canListen ? .echoed : .linedUp
        }
    }

    private func landTogether() {
        step = .together
        let latency = sound.knockOnAll(heardAt: [:])
        after(latency) { [self] in
            for actor in actors {
                hop(actor.id)
            }
            warmth.target = 1
        }
        after(latency + 3.4) { [self] in leave() }
    }

    private func leave() {
        step = .leaving
        watched = traveller.id
        hop(traveller.id, strength: 0.15)
        after(0.34) { [self] in
            flight = 0
            after(Self.flightTime) { [self] in finish() }
        }
    }

    private func finish() {
        step = .over
        cues = []
        listening?.cancel()
        sound.end()
        ended()
    }

    // MARK: - Moving

    /// - Parameter elapsed: Seconds since the last frame.
    func advance(by elapsed: Double) {
        // After a stall, pick up where it was instead of leaping ahead.
        let elapsed = min(elapsed, 1 / 20)
        time += elapsed
        let due = cues.filter { $0.time <= time }
        cues.removeAll { $0.time <= time }
        due.forEach { $0.action() }

        warmth.step(elapsed)
        if step != .peeking, step != .falling {
            arrival = min(arrival + elapsed / Self.arrivalTime, 1)
        }
        if let flight {
            self.flight = min(flight + elapsed / Self.flightTime, 1)
        }
        let watching = watched.flatMap { id in actors.first { $0.id == id } }
        for index in actors.indices {
            var actor = actors[index]
            if let watching {
                actor.look(at: watching.id == actor.id ? nil : (watching.x, flight.map { 3 + 18 * $0 } ?? watching.shape.height * 0.6))
            } else {
                actor.look(at: actor.isHome ? glance ?? pointer : nil)
            }
            actor.advance(by: elapsed)
            actors[index] = actor
        }
        if step == .falling, actors[0].height == 0 {
            land()
        } else if step == .gathering, actors.allSatisfy(\.isHome) {
            step = .gathered
        }
    }

    private func after(_ delay: Double, _ action: @escaping () -> Void) {
        cues.append((time + delay, action))
    }

    private func hop(_ id: String, strength: Double = 1) {
        if let index = actors.firstIndex(where: { $0.id == id }) {
            actors[index].hop(strength: strength)
        }
    }
}
