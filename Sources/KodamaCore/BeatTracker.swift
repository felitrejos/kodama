import Foundation

/// When the music's beats fall.
public struct Beat: Equatable, Sendable {
    /// Seconds from one beat to the next.
    public let period: Double
    /// When one of them falls, on the clock the music was timed with.
    public let time: Double
    /// How energetic the music is, 0 to 1: faster, and louder all of a sudden more often.
    public let energy: Double

    public init(period: Double, time: Double, energy: Double) {
        self.period = period
        self.time = time
        self.energy = energy
    }
}

/// Finds the beat in music as it plays, from how suddenly it gets louder.
public struct BeatTracker {
    /// Looks at the music in steps this long.
    private static let step = 0.01
    /// How much music it goes by, and the least it needs.
    private static let memory = 8.0
    private static let minimum = 3.5
    /// Beats people move to, in seconds apart: 180 to 60 a minute, 120 above all.
    private static let periods = 0.33...1.0
    private static let favourite = 0.5
    /// How alike the music has to be from one beat to the next, and less once it has a beat,
    /// which a quiet bar doesn't take away. It changes to another only for one this many times
    /// as good, as when the next song starts.
    private static let confidence: (finding: Float, keeping: Float, changing: Float) = (0.24, 0.07, 1.25)

    private let stepFrames: Int
    /// How much of what came before is left after each frame, for the bass and all of it.
    private let bassDecay: Float
    private var bass: Float = 0
    private var levels = (bass: Float(0), all: Float(0))
    /// Samples left over from the last piece, less than a step.
    private var rest: [Float] = []
    /// How much louder each step was than the one before, oldest first.
    private var onsets: [Float] = []
    /// When the step after the last one starts.
    private var end = 0.0
    public private(set) var beat: Beat?

    public init(sampleRate: Double) {
        self.init(stepFrames: Int(sampleRate * Self.step), bassDecay: Float(exp(-2 * .pi * 150 / sampleRate)))
    }

    private init(stepFrames: Int, bassDecay: Float) {
        self.stepFrames = stepFrames
        self.bassDecay = bassDecay
    }

    /// Takes the next piece of music. One that doesn't follow on from the last starts over.
    /// - Parameter time: When its first sample was heard.
    public mutating func hear(_ samples: [Float], at time: Double) {
        let start = time - Double(rest.count) / Double(stepFrames) * Self.step
        if abs(start - end) > Self.step {
            self = BeatTracker(stepFrames: stepFrames, bassDecay: bassDecay)
            end = time
        } else {
            // Clocks drift apart; this one is right.
            end = start
        }
        let music = rest + samples
        var frame = 0
        while frame + stepFrames <= music.count {
            onsets.append(onset(music[frame..<frame + stepFrames]))
            frame += stepFrames
            end += Self.step
        }
        rest = Array(music[frame...])
        onsets.removeFirst(max(onsets.count - Int(Self.memory / Self.step), 0))
        beat = find()
    }

    private mutating func onset(_ step: ArraySlice<Float>) -> Float {
        var energy = (bass: Float(0), all: Float(0))
        for sample in step {
            bass = sample + (bass - sample) * bassDecay
            energy.bass += bass * bass
            energy.all += sample * sample
        }
        // Loudness is heard in proportions, down to where there's hardly any.
        let now = (bass: log(energy.bass / Float(stepFrames) + 1e-6), all: log(energy.all / Float(stepFrames) + 1e-6))
        defer { levels = now }
        return onsets.isEmpty ? 0 : 1.5 * max(now.bass - levels.bass, 0) + max(now.all - levels.all, 0)
    }

    private func find() -> Beat? {
        guard onsets.count >= Int(Self.minimum / Self.step) else {
            return nil
        }
        let mean = onsets.reduce(0, +) / Float(onsets.count)
        // Beats a hair off the grid still count.
        let smooth = onsets.indices.map { index -> Float in
            let around = max(index - 2, 0)...min(index + 2, onsets.count - 1)
            return around.reduce(0) { $0 + (onsets[$1] - mean) * (3 - Float(abs($1 - index))) } / 9
        }
        let power = smooth.reduce(0) { $0 + $1 * $1 } / Float(smooth.count)
        guard power > 0.002 else {
            return nil
        }
        func likeness(after lag: Double) -> Float {
            let whole = Int(lag)
            let part = Float(lag - Double(whole))
            let count = smooth.count - whole - 1
            guard count > smooth.count / 4 else {
                return 0
            }
            var sum: Float = 0
            for index in 0..<count {
                sum += smooth[index] * (smooth[index + whole] * (1 - part) + smooth[index + whole + 1] * part)
            }
            return sum / Float(count) / power
        }
        // A beat repeats after two and four of them too, which also tells its length closer.
        func likeness(of period: Double) -> Float {
            let lag = period / Self.step
            return (likeness(after: lag) + likeness(after: 2 * lag) + likeness(after: 4 * lag)) / 3
        }
        /// The beat most like the music, leaning towards one `width` octaves around `expected`.
        func best(around expected: Double, width: Double) -> (period: Double, likeness: Float, strength: Float) {
            func strength(of period: Double) -> Float {
                likeness(of: period) * Float(exp(-0.5 * pow(log2(period / expected) / width, 2)))
            }
            func strongest(_ periods: StrideThrough<Double>) -> Double {
                periods.map { ($0, strength(of: $0)) }.max { $0.1 < $1.1 }!.0
            }
            let coarse = strongest(stride(from: Self.periods.lowerBound, through: Self.periods.upperBound, by: 0.004))
            let period = strongest(stride(from: coarse - 0.005, through: coarse + 0.005, by: 0.0005))
            return (period, likeness(of: period), strength(of: period))
        }
        let fresh = best(around: Self.favourite, width: 0.9)
        var kept = beat.map { best(around: $0.period, width: 0.3) }
        if let still = kept, still.likeness < Self.confidence.keeping {
            kept = nil
        }
        let isNew = kept.map { !isSameBeat(fresh.period, $0.period) && fresh.likeness > $0.likeness * Self.confidence.changing } ?? true
        guard let period = isNew && fresh.strength > Self.confidence.finding ? fresh.period : kept?.period else {
            return nil
        }
        let liveliness = (Double(mean) - 0.3) / 0.45, speed = (60 / period - 70) / 80
        return Beat(
            period: period, time: end - age(ofLastBeat: period, in: smooth) * Self.step,
            energy: 0.6 * min(max(liveliness, 0), 1) + 0.4 * min(max(speed, 0), 1))
    }

    /// Whether one is as long as the other, or twice or half as long, which is the same music
    /// counted another way.
    private func isSameBeat(_ one: Double, _ other: Double) -> Bool {
        abs(remainder(log2(one / other), 1)) < 0.06
    }

    /// How many steps ago the last beat fell. Newer music says more.
    private func age(ofLastBeat period: Double, in smooth: [Float]) -> Double {
        let lag = period / Self.step
        func strength(_ age: Double) -> Float {
            var sum: Float = 0
            var weight: Float = 1
            var position = Double(smooth.count - 1) - age
            while position >= 0 {
                sum += smooth[Int(position.rounded())] * weight
                weight *= 0.93
                position -= lag
            }
            return sum
        }
        return stride(from: 0, to: lag, by: 0.5).map { ($0, strength($0)) }.max { $0.1 < $1.1 }!.0 + 0.5
    }
}
