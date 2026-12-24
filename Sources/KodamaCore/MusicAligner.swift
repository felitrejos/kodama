import Accelerate

/// Finds when a speaker's music reaches the microphone, without a test signal.
public enum MusicAligner {
    /// Extra sound to hand over from before and after the part to search, in seconds. A held
    /// note seems to start wherever a recording is cut, so the cuts belong out of the way.
    public static let margin = 0.25
    /// Low notes ring on in a room and look alike a moment later, so timing goes by these.
    static let band = 1_000.0...8_000.0
    /// How far an arrival stands out from everything else heard. Rooms without one stay under 7.
    static let minimumClarity: Float = 10
    /// Enough where a speaker is expected, since there's less room for something else.
    static let minimumClarityNearby: Float = 7
    /// The first arrival at least this strong next to the strongest is the speaker itself.
    static let directShare: Float = 0.3
    /// How far an arrival stands out from the few milliseconds around it. Held notes without
    /// a beat only give a wide hump.
    static let minimumSharpness: Float = 3
    /// A speaker and its reflections come within this many seconds. Anything nearly as strong
    /// farther away means there's no telling which one is real.
    static let reach = 0.08
    /// The widest window that counts as knowing where a speaker is, in seconds.
    static let nearby = 0.15
    /// The music is matched a second at a time.
    static let window = 1.0
    /// How much later every second a speaker may be getting while it settles, in seconds. That
    /// blurs its arrival, until the music is stretched to match.
    static let creeps = stride(from: -SettlingCurve.fastestCreep, through: SettlingCurve.fastestCreep, by: 0.000_25)

    /// How long after it was played `reference` is heard in `recording`, in seconds, or nil if
    /// it isn't clearly there. For a speaker that's moving, it goes by the middle of it.
    /// - Parameter recording: Starts a `margin` before the reference was played, and goes on for
    ///   as long as an arrival may take and another `margin` after it ended.
    /// - Parameter window: When the speaker could be heard, in seconds. The narrower, the
    ///   fainter it can be.
    public static func arrival(of reference: [Float], in recording: [Float], sampleRate: Double, within window: ClosedRange<Double> = 0...(.infinity)) -> Double? {
        let arrivals = creeps.compactMap { creep in
            let stretched = resample(reference, from: sampleRate, to: sampleRate * (1 + creep))
            return steadyArrival(of: stretched, in: recording, sampleRate: sampleRate, within: window).map { arrival in
                (time: arrival.time + creep * Double(reference.count) / sampleRate / 2, clarity: arrival.clarity)
            }
        }
        return arrivals.max { $0.clarity < $1.clarity }?.time
    }

    private static func steadyArrival(of reference: [Float], in recording: [Float], sampleRate: Double, within expected: ClosedRange<Double>) -> (time: Double, clarity: Float)? {
        let frames = { (seconds: Double) in Int(seconds * sampleRate) }
        let (window, margin) = (frames(window), frames(margin))
        let lags = recording.count - reference.count - 2 * margin
        // An arrival right behind another belongs to it.
        let blur = max(frames(0.0004), 1)
        guard reference.count >= window, lags > blur else {
            return nil
        }

        var total = [Float](repeating: 0, count: lags - blur + 1)
        // Squeezing the music can cost its last second a few frames.
        for second in 0..<Int((Double(reference.count) / Double(window)).rounded()) {
            let start = min(second * window, reference.count - window)
            let response = CrossCorrelation.response(
                of: Array(reference[start..<start + window]),
                in: faded(recording[start..<start + window + lags + 2 * margin], over: margin),
                band: band, sampleRate: sampleRate)
            guard response.count >= margin + lags else {
                return nil
            }
            let blurred = vDSP.slidingWindowSum(response[margin..<margin + lags], usingWindowLength: blur)
            let usual = median(blurred)
            // A silent second says nothing.
            if usual > 0 {
                total = vDSP.add(total, vDSP.divide(blurred, usual))
            }
        }

        let usual = median(total)
        let (first, last) = (frames(min(expected.lowerBound, 60)), frames(min(expected.upperBound, 60)))
        for index in total.indices where index < first || index > last {
            total[index] = 0
        }
        let isFollowing = last - first < frames(nearby)
        let clear = usual * (isFollowing ? minimumClarityNearby : minimumClarity)
        let strongest = vDSP.maximum(total)
        guard usual > 0, strongest >= clear else {
            return nil
        }
        // The walls send the music back a little later, sometimes louder than it came, so a
        // speaker is where it's heard first. Following one, stay with the same arrival.
        let candidates = total.indices.dropFirst().dropLast().filter { index in
            total[index] >= max(strongest * directShare, clear)
                && total[index] >= total[index - 1] && total[index] >= total[index + 1]
                && isSharp(total, at: index, near: frames(0.0015), far: frames(0.004))
        }
        let middle = (first + last) / 2
        guard let direct = isFollowing ? candidates.min(by: { abs($0 - middle) < abs($1 - middle) }) : candidates.first else {
            return nil
        }
        let elsewhere = total[..<max(direct - frames(reach), 0)] + total[min(direct + frames(reach), total.count)...]
        guard elsewhere.allSatisfy({ $0 <= strongest / 2 }) else {
            return nil
        }
        return ((Double(direct) + Double(blur - 1) / 2) / sampleRate, strongest / usual)
    }

    /// Whether a peak stands out from what's between `near` and `far` frames away on both sides.
    private static func isSharp(_ values: [Float], at index: Int, near: Int, far: Int) -> Bool {
        let sides = [max(index - far, 0)..<max(index - near, 0), min(index + near, values.count)..<min(index + far, values.count)]
        return sides.allSatisfy { $0.isEmpty || values[index] >= minimumSharpness * median(Array(values[$0])) }
    }

    private static func faded(_ samples: ArraySlice<Float>, over edge: Int) -> [Float] {
        var samples = Array(samples)
        for index in 0..<edge {
            let part = Float(index) / Float(edge)
            let level = part * part * (3 - 2 * part)
            samples[index] *= level
            samples[samples.count - 1 - index] *= level
        }
        return samples
    }

    private static func median(_ values: [Float]) -> Float {
        values.sorted()[values.count / 2]
    }

    /// Linear resampling, enough for correlating music recorded at another rate.
    public static func resample(_ samples: [Float], from sourceRate: Double, to targetRate: Double) -> [Float] {
        guard sourceRate != targetRate, sourceRate > 0, samples.count > 1 else {
            return samples
        }
        let ratio = sourceRate / targetRate
        let count = Int(Double(samples.count - 1) / ratio)
        return (0..<count).map { index in
            let position = Double(index) * ratio
            let lower = Int(position)
            let fraction = Float(position - Double(lower))
            return samples[lower] * (1 - fraction) + samples[min(lower + 1, samples.count - 1)] * fraction
        }
    }
}
