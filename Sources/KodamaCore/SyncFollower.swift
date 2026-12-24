/// What Kodama has found out by ear about speakers playing together since they started: where
/// each one is, whether they land together, and what to listen to next.
///
/// Times are in seconds since the speakers started. Latencies leave out any delay added on
/// purpose.
public struct SyncFollower<Key: Hashable & Sendable>: Sendable {
    public typealias Point = SettlingCurve.Point

    public enum Step: Equatable, Sendable {
        /// They land together as they are. Worth saving once it comes with how the wireless
        /// ones settled, since before that they may still be moving.
        case keep(settling: [Key: SettlingCurve]?)
        /// Each has to play this much later. `isUnlikeLastTime` when it stops making up for how
        /// they settled then, so they go on from where they are.
        case move([Key: Double], isUnlikeLastTime: Bool)
        /// Nothing to go by yet.
        case wait
    }

    public enum Status: Equatable, Sendable {
        /// Being brought in step.
        case syncing
        /// Heard landing together.
        case inStep
        /// Lined up before, but not heard since they started.
        case aligned
        case unaligned
    }

    /// Listens in a row that miss a speaker nobody has heard yet before giving up on it.
    private static var patience: Int { 3 }

    private let wireless: Set<Key>
    private let wired: Set<Key>
    private var tracker = SyncTracker<Key>()
    private var settling: Settling<Key>
    /// Where each wired speaker was heard last.
    private var places: [Key: Double] = [:]
    /// Wired speakers heard at the same place twice in a row. They don't move, so there's no
    /// need to listen to them again.
    private var certain: Set<Key> = []
    private var everHeard: Set<Key> = []
    private var misses: [Key: Int] = [:]
    private var isDisturbed = false

    /// - Parameters:
    ///   - curves: How the wireless speakers settled last time.
    ///   - isFromStart: Whether they just started, so it will hear them settle.
    public init(wireless: Set<Key>, wired: Set<Key>, curves: [Key: SettlingCurve] = [:], isFromStart: Bool = true) {
        self.wireless = wireless
        self.wired = wired
        settling = Settling(curves: curves, isFromStart: isFromStart)
    }

    /// How long to wait before the next listen.
    public var wait: Duration {
        tracker.wait
    }

    /// The speakers to listen to next. Wired ones by themselves have to be heard landing
    /// together once, and then there's nothing left to listen for.
    public var unknown: Set<Key> {
        wireless.isEmpty && !tracker.isInStep ? wired : wireless.union(wired.subtracting(certain))
    }

    /// Whether there's a speaker the microphone can't hear, like most headphones. Listening
    /// again would only turn the music down for nothing.
    public var isOutOfEarshot: Bool {
        misses.values.contains { $0 >= Self.patience }
    }

    /// - Parameters:
    ///   - isAligned: Whether they were lined up before.
    ///   - canListen: Whether there's music to listen to and a microphone to do it with.
    public func status(isAligned: Bool, canListen: Bool) -> Status {
        if tracker.isInStep {
            return .inStep
        }
        if canListen, !tracker.isLost, !isOutOfEarshot {
            return .syncing
        }
        return isAligned && !isDisturbed ? .aligned : .unaligned
    }

    /// How much later each speaker has to play than it will once it has settled.
    public func leads(at time: Double) -> [Key: Double] {
        settling.leads(at: time)
    }

    /// Between which latencies to listen for a speaker, or nil if it could be anywhere.
    public func expected(_ key: Key, at time: Double) -> ClosedRange<Double>? {
        wireless.contains(key) ? settling.expected(key, at: time) : nil
    }

    /// - Parameters:
    ///   - points: Where each of the `unknown` speakers was heard, leaving out those that
    ///     weren't, or nil if the music was too quiet to tell.
    ///   - delays: How much later each speaker was playing on purpose.
    public mutating func heard(_ points: [Key: Point]?, delays: [Key: Double], at time: Double) -> Step {
        guard let points else {
            _ = tracker.heard(nil)
            return .wait
        }
        for key in unknown where !everHeard.contains(key) {
            misses[key] = points[key] == nil ? misses[key, default: 0] + 1 : nil
        }
        everHeard.formUnion(points.keys)
        for key in wired {
            guard let latency = points[key]?.latency else {
                continue
            }
            if let place = places[key], abs(place - latency) < SyncCheck.unheard {
                certain.insert(key)
            }
            places[key] = latency
        }

        let latencies = places.filter { certain.contains($0.key) }.merging(points.mapValues(\.latency)) { $1 }
        let arrivals = latencies.reduce(into: [:]) { $0[$1.key] = $1.value + delays[$1.key, default: 0] }
        let step = tracker.heard(arrivals.count == wireless.count + wired.count ? arrivals : nil)
        for key in wireless {
            settling.note(points[key], for: key, isBelieved: step != .wait)
        }
        switch step {
        case .keep:
            isDisturbed = false
            return .keep(settling: settling.settled(at: time))
        case .move(let corrections):
            let isFar = corrections.values.contains { $0 > SyncTracker<Key>.largestNudge }
            if isFar {
                settling.forgetLastTime()
            }
            return .move(corrections, isUnlikeLastTime: isFar)
        case .wait:
            return .wait
        }
    }

    /// A speaker cut out or changed how it's connected, so it may not be where it was.
    public mutating func disturb() {
        settling = Settling(isFromStart: false)
        tracker.disturb()
        certain = []
        misses = [:]
        isDisturbed = true
    }
}
