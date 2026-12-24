import CoreAudio
import Foundation
import KodamaCore
import OSLog

/// Listens to the music to time the speakers playing together, one at a time while the others
/// fade out for a moment. No chirps: it compares what the microphone hears with what Kodama
/// played.
///
/// The Mac's own speakers sit next to its microphone and drown out one across the room, so
/// there's no telling them apart while they all play.
@MainActor
struct SyncChecker {
    /// What each check heard, to read in Console. Speakers go by how they're connected, since
    /// their names can hold yours.
    static let log = Logger(subsystem: "com.felipetrejos.kodo", category: "sync")
    private static let listenSeconds = 3.0
    private static let fadeSteps = 10
    private static let fadeStep: Duration = .milliseconds(30)

    let engine: UnisonEngine
    let microphone: AudioDevice
    /// How long the slowest speaker says it takes, in seconds.
    let slowestLatency: Double
    /// How much later each speaker plays, by UID, in seconds.
    let delays: [String: Double]
    /// Turns speakers down for a moment, by UID, on top of their own volume.
    let fade: ([String: Float]) -> Void
    /// Between which times a speaker should be heard, in seconds after Kodama played the
    /// music and leaving out its delay, or nil if it could be anywhere.
    let expected: (AudioDevice) -> ClosedRange<Double>?

    enum Failure: Error {
        /// There was hardly any music to go by.
        case tooQuiet
    }

    struct Arrival {
        /// Seconds after Kodama played the music.
        let time: Double
        /// The middle of the listen.
        let heardAt: ContinuousClock.Instant
    }

    /// When each of `outputs` is heard. Leaves out those the microphone can't make out.
    func arrivals(of outputs: [AudioDevice]) async throws -> [String: Arrival] {
        // What a speaker reports can be well off, so this looks a good deal further.
        let latest = slowestLatency + 0.8
        let turn = Double(Self.fadeSteps) * 0.03 + latest + MusicAligner.margin + Self.listenSeconds + latest
        let recorder = MicrophoneRecorder(device: microphone, maximumSeconds: Double(outputs.count) * (turn + 3) + 5)
        try recorder.start()
        var levels = Dictionary(uniqueKeysWithValues: engine.outputs.map { ($0.uid, Float(1)) })
        defer {
            recorder.stop()
            fade([:])
        }

        var arrivals: [String: Arrival] = [:]
        for output in outputs {
            try await fade(from: &levels, to: levels.keys.reduce(into: [:]) { $0[$1] = $1 == output.uid ? 1 : 0 })
            // The speakers go on playing what they already had.
            try await Task.sleep(for: .seconds(slowestLatency + 0.2))
            let heardAt = ContinuousClock.now + .seconds(Self.listenSeconds / 2)
            let arrival = try await listen(with: recorder, for: output, until: latest)
            arrivals[output.uid] = arrival.map { Arrival(time: $0, heardAt: heardAt) }
            Self.log.notice("Heard \(String(describing: output.transport), privacy: .public) after \(arrival.map { String(format: "%.1f ms", $0 * 1000) } ?? "nothing", privacy: .public)")
        }
        try await fade(from: &levels, to: levels.mapValues { _ in 1 })
        return arrivals
    }

    private func window(for output: AudioDevice, until latest: Double) -> ClosedRange<Double> {
        let delay = delays[output.uid, default: 0]
        if let expected = expected(output) {
            return (expected.lowerBound + delay)...(expected.upperBound + delay)
        }
        // Core Audio holds every speaker back to match the slowest one, so none is heard
        // long before that.
        return (slowestLatency / 2 + delay)...(latest + delay)
    }

    private func fade(from levels: inout [String: Float], to target: [String: Float]) async throws {
        let start = levels
        for step in 1...Self.fadeSteps {
            let part = Float(step) / Float(Self.fadeSteps)
            fade(start.merging(target) { $0 + ($1 - $0) * part })
            try await Task.sleep(for: Self.fadeStep)
        }
        levels = target
    }

    private func listen(with recorder: MicrophoneRecorder, for output: AudioDevice, until latest: Double) async throws -> Double? {
        let start = AudioGetCurrentHostTime()
        try await Task.sleep(for: .seconds(Self.listenSeconds + 0.1))
        // Read the played music right away, while it's still in the history.
        guard let program = engine.program(from: start, seconds: Self.listenSeconds), loudness(of: program) > 0.003 else {
            throw Failure.tooQuiet
        }
        let heard = try await recorder.samples(
            from: start - AudioConvertNanosToHostTime(UInt64(MusicAligner.margin * 1e9)),
            seconds: Self.listenSeconds + latest + 2 * MusicAligner.margin)
        let (rate, engineRate, window) = (recorder.sampleRate, engine.sampleRate, window(for: output, until: latest))
        return await Task.detached {
            MusicAligner.arrival(of: MusicAligner.resample(program, from: engineRate, to: rate), in: heard, sampleRate: rate, within: window)
        }.value
    }

    private func loudness(of samples: [Float]) -> Float {
        guard !samples.isEmpty else {
            return 0
        }
        return (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }
}
