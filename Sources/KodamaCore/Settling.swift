/// Follows wireless speakers from the moment they start: makes up for how they settled last
/// time, says where to listen for each one, and notes how they settle this time.
///
/// Latencies are how long after it was played a speaker's music is heard, leaving out any
/// delay added on purpose. Times are in seconds since the speakers started.
public struct Settling<Key: Hashable & Sendable>: Sendable {
    public typealias Point = SettlingCurve.Point

    /// Far enough to either side of where a speaker should be, in seconds.
    private static var leeway: Double { 0.03 }
    /// Listens in a row that miss a speaker before it could be anywhere again.
    private static var patience: Int { 2 }
    /// Heard at the same place this long apart, a speaker has stopped moving.
    private static var rest: Double { 10 }
    /// Once it has held for this long, whatever moves it later isn't settling.
    private static var hold: Double { 60 }
    /// Heard for the first time later than this, a speaker may have settled already.
    private static var start: Double { 60 }

    /// How each speaker settled last time, while this time looks the same.
    private var curves: [Key: SettlingCurve]
    /// Where each speaker was heard until it held.
    private var heard: [Key: [Point]] = [:]
    /// Where each speaker was heard last.
    private var places: [Key: Point] = [:]
    /// Heard, but too surprising to go by until it's heard again.
    private var doubted: [Key: Point] = [:]
    private var misses: [Key: Int] = [:]
    private let isFromStart: Bool

    /// - Parameters:
    ///   - curves: How each speaker settled last time.
    ///   - isFromStart: Whether the speakers just started, so how they settle is worth noting.
    public init(curves: [Key: SettlingCurve] = [:], isFromStart: Bool = true) {
        self.curves = curves
        self.isFromStart = isFromStart
    }

    /// How much later each speaker has to play than it will once it has settled.
    public func leads(at time: Double) -> [Key: Double] {
        curves.compactMapValues { curve in
            time < curve.duration ? curve.settled - curve.latency(at: time) : nil
        }
    }

    /// Between which latencies to listen for a speaker, or nil if it could be anywhere.
    public func expected(_ key: Key, at time: Double) -> ClosedRange<Double>? {
        guard misses[key, default: 0] < Self.patience else {
            return nil
        }
        if let last = places[key] {
            let moved = curves[key].map { $0.latency(at: time) - $0.latency(at: last.time) } ?? 0
            let creep = curves[key] == nil ? min(SettlingCurve.fastestCreep * (time - last.time), Self.leeway) : 0
            return (last.latency + moved - Self.leeway)...(last.latency + moved + creep + Self.leeway)
        }
        return curves[key].map { ($0.latency(at: time) - Self.leeway)...($0.latency(at: time) + Self.leeway) }
    }

    /// Notes where a speaker was heard, or that it wasn't.
    /// - Parameter isBelieved: Whether it fits, or was heard there twice.
    public mutating func note(_ point: Point?, for key: Key, isBelieved: Bool) {
        guard let point else {
            misses[key, default: 0] += 1
            return
        }
        guard isBelieved else {
            misses[key, default: 0] += 1
            doubted[key] = point
            return
        }
        misses[key] = 0
        if let doubted = doubted.removeValue(forKey: key), abs(doubted.latency - point.latency) < Self.leeway {
            add(doubted, for: key)
        }
        add(point, for: key)
    }

    private mutating func add(_ point: Point, for key: Key) {
        places[key] = point
        if !Self.holds(heard[key, default: []], for: Self.hold) {
            heard[key, default: []].append(point)
        }
    }

    /// Whether a speaker was heard at the last of these places `seconds` before that too.
    private static func holds(_ points: [Point], for seconds: Double) -> Bool {
        guard let last = points.last else {
            return false
        }
        return points.contains { last.time - $0.time >= seconds && abs(last.latency - $0.latency) < SyncCheck.unheard }
    }

    /// This time isn't like last time, so from now on it goes by what it hears.
    public mutating func forgetLastTime() {
        curves = [:]
    }

    /// How each speaker settled, once none of them moves anymore; nil before that. Leaves out
    /// those it only heard once they had settled.
    public func settled(at time: Double) -> [Key: SettlingCurve]? {
        guard leads(at: time).isEmpty else {
            return nil
        }
        var settled: [Key: SettlingCurve] = [:]
        for (key, points) in heard {
            guard Self.holds(points, for: Self.rest), let curve = SettlingCurve(points) else {
                return nil
            }
            if let known = curves[key] {
                settled[key] = known.updated(with: curve)
            } else if isFromStart, points[0].time < Self.start {
                settled[key] = curve
            }
        }
        return settled
    }
}
