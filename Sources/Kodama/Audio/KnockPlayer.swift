import AVFAudio
import KodamaCore

extension SpiritShape {
    /// The note its wood rings at: the bigger the block, the lower.
    var pitch: Double {
        switch self {
        case .buds: 1_050
        case .laptop: 780
        case .display: 640
        case .headphones: 580
        case .bookshelf: 500
        case .tower: 390
        }
    }
}

/// Knocks on a spirit, heard from the speaker it stands for. Starting a sound takes long
/// enough to hold up a frame, so it happens off the main thread.
actor KnockPlayer {
    private static let sampleRate = 48_000.0
    private var players: [AVAudioPlayer] = []

    /// - Parameter gain: Kodama's own volume for the speaker, if it has one.
    nonisolated func play(_ shape: SpiritShape, on output: AudioDevice, gain: Float?) {
        Task { await start(pitch: shape.pitch, on: output.uid, gain: gain) }
    }

    private func start(pitch: Double, on uid: String, gain: Float?) {
        players.removeAll { !$0.isPlaying }
        guard let player = try? AVAudioPlayer(data: Self.wave(Knock.samples(pitch: pitch, sampleRate: Self.sampleRate))) else {
            return
        }
        player.currentDevice = uid
        player.volume = gain ?? 1
        player.play()
        players.append(player)
    }

    /// A WAV file of mono 16-bit samples.
    private static func wave(_ samples: [Float]) -> Data {
        var data = Data()
        func append(_ value: some FixedWidthInteger) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let byteCount = UInt32(samples.count * 2)
        data.append(contentsOf: "RIFF".utf8)
        append(36 + byteCount)
        data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(sampleRate))
        append(UInt32(sampleRate) * 2)
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: "data".utf8)
        append(byteCount)
        for sample in samples {
            append(Int16(max(-1, min(1, sample)) * Float(Int16.max)))
        }
        return data
    }
}
