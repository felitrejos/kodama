import Accelerate

/// Cross-correlation through the FFT, shared by the chirp and music detectors.
enum CrossCorrelation {
    /// `result[k]` compares `reference` with `recording` shifted left by `k` frames.
    static func correlate(_ reference: [Float], with recording: [Float]) -> [Float] {
        guard let result = transform(reference, recording, weigh: { _, _ in { _ in 1 } }) else {
            return []
        }
        return Array(result.real.prefix(recording.count))
    }

    /// How strongly `reference` is heard in `recording` when it's shifted left by `k` frames,
    /// going by the pitches within `band` alone.
    ///
    /// Dividing by what was played turns music, which resembles itself a moment later, into a
    /// sharp spike for each arrival. Pitches the music barely had are left out in proportion,
    /// since all they'd add is the room's noise.
    static func response(of reference: [Float], in recording: [Float], band: ClosedRange<Double>, sampleRate: Double) -> [Float] {
        let result = transform(reference, recording, weigh: { power, length in
            let bins = Int(band.lowerBound * Double(length) / sampleRate)...Int(band.upperBound * Double(length) / sampleRate)
            let floor = 0.3 * vDSP.mean(power[bins])
            return { bins.contains($0) ? 1 / (power[$0] + floor) : 0 }
        })
        guard let result else {
            return []
        }
        return (0..<recording.count).map { result.real[$0] * result.real[$0] + result.imaginary[$0] * result.imaginary[$0] }
    }

    /// - Parameter weigh: Given the power of each frequency in the reference and how many
    ///   frequencies there are, returns the weight of each.
    private static func transform(
        _ reference: [Float], _ recording: [Float], weigh: ([Float], Int) -> (Int) -> Float
    ) -> (real: [Float], imaginary: [Float])? {
        var length = 1
        while length < recording.count + reference.count {
            length <<= 1
        }
        guard
            let forward = try? vDSP.DiscreteFourierTransform(count: length, direction: .forward, transformType: .complexComplex, ofType: Float.self),
            let inverse = try? vDSP.DiscreteFourierTransform(count: length, direction: .inverse, transformType: .complexComplex, ofType: Float.self)
        else {
            return nil
        }

        let zeros = [Float](repeating: 0, count: length)
        let heard = run(forward, real: padded(recording, to: length), imaginary: zeros)
        let played = run(forward, real: padded(reference, to: length), imaginary: zeros)
        let weight = weigh((0..<length).map { played.real[$0] * played.real[$0] + played.imaginary[$0] * played.imaginary[$0] }, length)

        var productReal = [Float](repeating: 0, count: length)
        var productImaginary = [Float](repeating: 0, count: length)
        for index in 0..<length {
            let scale = weight(index) / Float(length)
            productReal[index] = scale * (heard.real[index] * played.real[index] + heard.imaginary[index] * played.imaginary[index])
            productImaginary[index] = scale * (heard.imaginary[index] * played.real[index] - heard.real[index] * played.imaginary[index])
        }
        return run(inverse, real: productReal, imaginary: productImaginary)
    }

    private static func run(
        _ transform: vDSP.DiscreteFourierTransform<Float>, real: [Float], imaginary: [Float]
    ) -> (real: [Float], imaginary: [Float]) {
        var outputReal = [Float](repeating: 0, count: real.count)
        var outputImaginary = [Float](repeating: 0, count: real.count)
        transform.transform(
            inputReal: real, inputImaginary: imaginary,
            outputReal: &outputReal, outputImaginary: &outputImaginary)
        return (outputReal, outputImaginary)
    }

    private static func padded(_ samples: [Float], to length: Int) -> [Float] {
        samples + [Float](repeating: 0, count: length - samples.count)
    }
}
