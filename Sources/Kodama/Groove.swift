import Foundation

/// How spirits rock while music plays: from side to side, reaching each side on a beat.
struct Groove: Equatable {
    /// With no beat to be found, an easy rhythm of its own.
    static let idle = Groove(period: 1.2, sides: 1, beat: .distantPast, landing: 0)

    /// Seconds from one beat to the next.
    let period: Double
    /// How many beats it takes from one side to the other.
    private let sides: Double
    /// When one of them is heard.
    let beat: Date
    /// How much a spirit gives on each beat, 0 to 1.
    let landing: Double

    static func following(period: Double, beat: Date) -> Groove {
        // Every beat would be a jitter in fast music.
        Groove(period: period, sides: period < 0.42 ? 2 : 1, beat: beat, landing: 1)
    }

    /// The same groove counted from another of its beats, so that at `time` a spirit is as near
    /// as it can be to where `other` has it. Which beat was heard last says nothing about sides,
    /// and a tempo that's hardly different is no reason to rock twice as often.
    func keepingSides(of other: Groove, at time: Date) -> Groove {
        let sides = abs(period / other.period - 1) < 0.05 ? other.sides : sides
        let groove = Groove(period: period, sides: sides, beat: beat, landing: landing)
        let ahead = (groove.rocks(at: time) - other.rocks(at: time)).remainder(dividingBy: 1)
        return Groove(period: period, sides: sides, beat: beat + (ahead * 2 * sides).rounded() * period, landing: landing)
    }

    /// How often it has gone there and back.
    private func rocks(at time: Date) -> Double {
        time.timeIntervalSince(beat) / period / (2 * sides)
    }

    /// Where a spirit is `lag` rocks behind, -1 to 1 from side to side, and how far down.
    func pose(at time: Date, lag: Double) -> (sway: Double, dip: Double) {
        let beats = time.timeIntervalSince(beat) / period
        let since = beats - lag * 2 * sides
        let phase = since - since.rounded(.down)
        return (cos(since / sides * .pi), landing * exp(-phase * 5) * (1 - exp(-phase * 40)))
    }
}

/// A groove easing over from the last one, so a new beat never makes a spirit jump.
struct Dance: Equatable {
    private static let ease = 0.7

    private(set) var groove = Groove.idle
    private var last = Groove.idle
    private var changed = Date.distantPast

    mutating func turn(to groove: Groove, at time: Date) {
        let groove = groove.keepingSides(of: self.groove, at: time)
        guard groove != self.groove else {
            return
        }
        last = self.groove
        self.groove = groove
        changed = time
    }

    func pose(at time: Date, lag: Double) -> (sway: Double, dip: Double) {
        let part = min(max(time.timeIntervalSince(changed) / Self.ease, 0), 1)
        let new = groove.pose(at: time, lag: lag)
        guard part < 1 else {
            return new
        }
        let old = last.pose(at: time, lag: lag)
        let eased = part * part * (3 - 2 * part)
        return (old.sway + (new.sway - old.sway) * eased, old.dip + (new.dip - old.dip) * eased)
    }
}
