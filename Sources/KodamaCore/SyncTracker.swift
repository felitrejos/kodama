/// Follows speakers playing together from one listen to the next, and says when to listen again.
///
/// A wireless speaker can take a minute or more to settle: its delay creeps up while it fills
/// its buffer, then holds. So speakers count as in step only once they've been heard landing
/// together. Until then every listen nudges them along. A big move, or any move once they're in
/// step, takes two listens that agree.
public struct SyncTracker<Key: Hashable & Sendable>: Sendable {
    public enum Step: Equatable, Sendable {
        /// They land together as they are, so their delays are worth keeping.
        case keep
        /// Each has to play this much later.
        case move([Key: Double])
        /// Nothing to go by yet.
        case wait
    }

    /// What wireless speakers take to start, and time for one more try.
    private static var soon: Duration { .seconds(4) }
    private static var shortest: Duration { .seconds(10) }
    private static var longest: Duration { .seconds(20 * 60) }
    /// A listen that asks for more than this may have been fooled.
    public static var largestNudge: Double { 0.03 }
    /// How much a settling speaker can move between two listens.
    private static var settling: Double { 0.02 }
    /// Listens in a row that heard nothing useful before it stops counting on them.
    private static var patience: Int { 3 }

    /// How long to wait before the next listen.
    public private(set) var wait = Self.soon
    /// Whether they've been heard landing together since they started or last moved.
    public private(set) var isInStep = false
    private var misses = 0
    /// What the last listen asked for, when it takes another to act on that.
    private var doubt: [Key: Double]?

    public init() {}

    /// Whether listening isn't getting anywhere: too quiet, too noisy or too far away.
    public var isLost: Bool {
        misses >= Self.patience
    }

    /// - Parameter arrivals: When each speaker was heard, in seconds, or nil if one wasn't.
    public mutating func heard(_ arrivals: [Key: Double]?) -> Step {
        guard let arrivals, let corrections = SyncCheck.corrections(for: arrivals) else {
            misses += 1
            if isInStep || misses > Self.patience {
                relax()
            } else {
                wait = Self.shortest
            }
            return .wait
        }
        misses = 0
        if corrections.values.allSatisfy({ $0 < SyncCheck.unheard }) {
            doubt = nil
            isInStep = true
            relax()
            return .keep
        }
        let isSure = corrections.values.allSatisfy { $0 <= Self.largestNudge }
        if isInStep || !isSure, !confirms(corrections) {
            doubt = corrections
            wait = Self.soon
            return .wait
        }
        doubt = nil
        isInStep = false
        wait = Self.shortest
        return .move(corrections)
    }

    /// A speaker cut out or changed how it's connected, so it may not be where it was.
    public mutating func disturb() {
        isInStep = false
        doubt = nil
        wait = Self.soon
    }

    private mutating func relax() {
        wait = min(max(wait * 2, Self.shortest), Self.longest)
    }

    /// Whether the last listen asked to move the same speakers about as far. One that's
    /// settling has moved on a little by now.
    private func confirms(_ corrections: [Key: Double]) -> Bool {
        guard let doubt else {
            return false
        }
        return corrections.allSatisfy { key, correction in
            let before = doubt[key, default: 0]
            return abs(correction - before) < Self.settling && (correction < SyncCheck.unheard || before >= SyncCheck.unheard)
        }
    }
}
