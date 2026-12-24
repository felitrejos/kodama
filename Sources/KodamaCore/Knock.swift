import Foundation

/// A knuckle on a hollow block of wood, made from the few ways such a block rings.
///
/// Each way of ringing is a decaying sine. Small blocks ring higher and die down sooner, which
/// is what makes them sound small.
public enum Knock {
    public static let duration = 0.45

    /// How high each way of ringing is next to the lowest, how loud, and how long it rings, in
    /// seconds, for a block that rings at `referencePitch`.
    private static let modes: [(ratio: Double, level: Double, decay: Double)] = [
        (0.53, 0.32, 0.060), (1, 1, 0.044), (1.49, 0.42, 0.026), (2.37, 0.30, 0.016), (3.71, 0.16, 0.009), (5.3, 0.07, 0.005),
    ]
    private static let referencePitch = 600.0

    /// - Parameter pitch: The block's main note, in hertz.
    public static func samples(pitch: Double, sampleRate: Double, amplitude: Float = 0.5) -> [Float] {
        let size = pow(referencePitch / pitch, 0.6)
        var noise = SteadyNoise()
        var rustle = 0.0
        let samples = (0..<Int(duration * sampleRate)).map { frame in
            let time = Double(frame) / sampleRate
            // The knuckle takes a moment to press in, so the start doesn't click.
            let onset = min(time / 0.0008, 1)
            let ringing = modes.reduce(0) { sum, mode in
                // Hit hard, wood starts a touch sharp and settles.
                let phase = 2 * Double.pi * pitch * mode.ratio * (time + 0.00025 * (1 - exp(-time / 0.006)))
                return sum + mode.level * exp(-time / (mode.decay * size)) * sin(phase)
            }
            rustle += 0.35 * (noise.next() - rustle)
            return onset * (ringing + 0.9 * rustle * exp(-time / 0.0035))
        }
        let peak = samples.reduce(0) { max($0, abs($1)) }
        let fadeFrames = Int(0.02 * sampleRate)
        return samples.enumerated().map { frame, sample in
            let fade = min(Double(samples.count - 1 - frame) / Double(fadeFrames), 1)
            return amplitude * Float(sample / peak * fade)
        }
    }

    /// The same noise every time, from -1 to 1.
    private struct SteadyNoise {
        private var state: UInt64 = 0x9E37_79B9_7F4A_7C15

        mutating func next() -> Double {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Double(state >> 11) / Double(1 << 52) - 1
        }
    }
}
