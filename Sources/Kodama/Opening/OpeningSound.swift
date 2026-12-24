import KodamaCore

/// What you hear in the opening.
@MainActor
protocol OpeningSound: AnyObject {
    /// Knocks on one speaker alone.
    func knock(on output: AudioDevice)
    /// Knocks on every speaker so each is heard its own offset after the first moment they all
    /// can be, in seconds by UID, or right then without one. Returns how long until then.
    func knockOnAll(heardAt offsets: [String: Double]) -> Double
    /// Whether there are two or more speakers a microphone could time.
    var canListen: Bool { get }
    /// Listens to each speaker in turn and returns how long after it's sent each one's sound
    /// arrives, by UID. Speakers it couldn't hear, or can't measure, are left out.
    func listen(hearing: @escaping (AudioDevice) -> Void) async -> [String: Double]
    /// Stops for good, and keeps what it measured for when the speakers play together.
    func end()
}

/// The opening on your real speakers.
@MainActor
final class SpeakerSound: OpeningSound {
    private let model: KodamaModel
    private let outputs: [AudioDevice]
    /// Those a microphone in the room can hear.
    private let audible: [AudioDevice]
    private let player = KnockPlayer()
    private var engine: UnisonEngine?
    private var outcome: CalibrationOutcome?
    /// Knocks on their way to the speakers the engine doesn't play.
    private var lateKnocks: [Task<Void, Never>] = []
    /// Told while macOS asks whether Kodama may use the microphone.
    var isAsking: (Bool) -> Void = { _ in }

    init(model: KodamaModel, outputs: [AudioDevice]) {
        self.model = model
        self.outputs = outputs
        audible = outputs.filter { ![.headphones, .buds].contains($0.spirit) }
        engine = audible.count > 1 ? makeEngine() : nil
    }

    /// An engine set up just as the one that plays these speakers together is, so what's
    /// measured on it holds there too. Without one, each speaker still knocks by itself.
    private func makeEngine() -> UnisonEngine? {
        let setups = EnginePlan.setups(sync: (audible, model.rooms.lead(of: audible)?.uid), destinations: [], defaultOutputID: nil, levelled: [], outputs: audible)
        guard let setup = setups[.kodama],
            let engine = try? UnisonEngine(
                outputs: audible, taps: [], clockUID: setup.clockUID, bufferFrames: setup.bufferFrames,
                knockPitches: audible.map(\.spirit.pitch)),
            (try? engine.start()) != nil
        else {
            return nil
        }
        engine.apply(delays: [:], gains: model.devices.kodamaGains)
        return engine
    }

    func knock(on output: AudioDevice) {
        player.play(output.spirit, on: output, gain: model.devices.kodamaGains[output.uid])
    }

    func knockOnAll(heardAt offsets: [String: Double]) -> Double {
        let (sends, latency) = KnockPlan.sends(
            heardAt: offsets,
            reported: Dictionary(uniqueKeysWithValues: outputs.map { ($0.uid, model.devices.reportedLatency(of: $0)) }),
            measured: arrivals)
        engine?.knock(waits: sends)
        for output in outputs where engine == nil || !audible.contains(output) {
            lateKnocks.append(Task {
                try? await Task.sleep(for: .seconds(sends[output.uid] ?? 0))
                if !Task.isCancelled {
                    knock(on: output)
                }
            })
        }
        return latency
    }

    /// How long each speaker the microphone heard took, by UID.
    private var arrivals: [String: Double] {
        outcome?.measurements.mapValues(\.latency) ?? [:]
    }

    var canListen: Bool {
        engine != nil
    }

    func listen(hearing: @escaping (AudioDevice) -> Void) async -> [String: Double] {
        // The story may have ended while macOS asked.
        guard engine != nil, await MicrophoneRecorder.isAllowed(isAsking: isAsking), let engine, let microphone = AudioDevice.calibrationMicrophone() else {
            return [:]
        }
        model.engines.setProgramMuted(true)
        defer { model.engines.setProgramMuted(false) }
        let calibrator = Calibrator(engine: engine, microphone: microphone, runs: 3, minimumAgreeing: 2)
        outcome = try? await calibrator.measure { output, _ in hearing(output) }
        return arrivals
    }

    /// The engine goes first: on its way out it puts the speakers' sample rates back, which
    /// would pull them from under the one that plays them next.
    func end() {
        lateKnocks.forEach { $0.cancel() }
        lateKnocks = []
        let clock = engine?.clockDevice.uid
        engine?.stop()
        engine = nil
        guard let outcome, let clock else {
            return
        }
        self.outcome = nil
        model.rooms.keepOpening(outcome, leadUID: clock, playing: model.store.isFirstRun && !model.store.settings.hasSeenOpening)
    }
}
