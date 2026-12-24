/// How long a speaker took at each moment after it started, as heard once while it settled.
///
/// A Bluetooth speaker's delay creeps up while it fills its buffer, then holds. It does so the
/// same way every time it starts, so having heard it once is enough to make up for it.
public struct SettlingCurve: Codable, Equatable, Sendable {
    public struct Point: Codable, Equatable, Sendable {
        /// Seconds since the speaker started playing.
        public var time: Double
        /// How long after it was played the music was heard, in seconds.
        public var latency: Double

        public init(time: Double, latency: Double) {
            self.time = time
            self.latency = latency
        }
    }

    /// The most a speaker gets later by every second while it settles, in seconds.
    static let fastestCreep = 0.001
    /// Points closer than this say the same thing, so only the newest is kept.
    private static let spacing = 4.0

    /// In the order they were heard. The last one is where it settled.
    public private(set) var points: [Point]

    /// - Parameter points: At least one, ending with where the speaker settled.
    public init?(_ points: [Point]) {
        guard !points.isEmpty else {
            return nil
        }
        self.points = points.sorted { $0.time < $1.time }
    }

    /// Where it ends up.
    public var settled: Double {
        points[points.count - 1].latency
    }

    /// When it's done moving, in seconds after it started.
    public var duration: Double {
        let moving = points.lastIndex { abs($0.latency - settled) >= SyncCheck.unheard }
        return moving.map { points[$0 + 1].time } ?? 0
    }

    public func latency(at time: Double) -> Double {
        guard let next = points.firstIndex(where: { $0.time > time }) else {
            return settled
        }
        guard next > 0 else {
            return points[0].latency
        }
        let (from, to) = (points[next - 1], points[next])
        return from.latency + (to.latency - from.latency) * (time - from.time) / (to.time - from.time)
    }

    /// Adds what was heard the next time it started, which counts for more where both say
    /// something. That may have been only from some time after the start.
    public func updated(with newer: SettlingCurve) -> SettlingCurve {
        let older = points.filter { point in
            point.time < max(newer.duration, newer.points[0].time) && !newer.points.contains { abs($0.time - point.time) < Self.spacing }
        }
        // It doesn't settle at exactly the same place each time.
        let shift = newer.settled - settled
        var curve = newer
        curve.points = older.map { Point(time: $0.time, latency: $0.latency + shift) } + newer.points
        curve.points.sort { $0.time < $1.time }
        // Once it holds, one more point says it all.
        let (duration, last) = (curve.duration, curve.points[curve.points.count - 1])
        curve.points.removeAll { $0.time > duration && $0 != last }
        return curve
    }
}
