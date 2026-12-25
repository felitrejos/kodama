import CoreAudio
import KodamaCore
import Observation

/// Finds the beat of what's playing while the menu is open, for the spirits to dance to.
@MainActor
@Observable
final class BeatListener {
    private(set) var dance = Dance()

    @ObservationIgnored private let store: SettingsStore
    @ObservationIgnored private let devices: Devices
    @ObservationIgnored private let rooms: Rooms
    @ObservationIgnored private let mixer: Mixer
    @ObservationIgnored private let engines: Engines
    @ObservationIgnored private let overhear: @MainActor (AudioDevice) throws -> Ear
    @ObservationIgnored private var listening: Task<Void, Never>?
    private static let interval: Duration = .seconds(1)

    init(store: SettingsStore, devices: Devices, rooms: Rooms, mixer: Mixer, engines: Engines, overhear: @escaping @MainActor (AudioDevice) throws -> Ear = Ear.overhearing) {
        self.store = store
        self.devices = devices
        self.rooms = rooms
        self.mixer = mixer
        self.engines = engines
        self.overhear = overhear
    }

    func setListens(_ listens: Bool) {
        listening?.cancel()
        listening = listens ? Task { [weak self] in await self?.listen() } : nil
    }

    private func listen() async {
        var ear: Ear?
        while !Task.isCancelled {
            if let engine = engines.programEngine {
                if ear?.engine !== engine {
                    ear = Ear(engine: engine, isOwn: false)
                }
            } else if let output = outputToOverhear {
                if ear?.isOwn != true || ear?.engine.outputs.first != output {
                    ear = try? overhear(output)
                }
            } else {
                ear = nil
            }
            if let heard = ear?.listen() {
                hear(heard, through: &ear!)
            } else if ear == nil {
                dance.turn(to: .idle, at: .now)
            }
            try? await Task.sleep(for: Self.interval)
        }
        dance.turn(to: .idle, at: .now)
    }

    /// Where the Mac plays by itself, while there's something to hear. Only once macOS is known
    /// to allow it, so opening the menu never brings up its question.
    private var outputToOverhear: AudioDevice? {
        store.settings.hearsApps && mixer.apps.contains(where: \.isPlaying) ? devices.defaultOutput : nil
    }

    private func hear(_ heard: (samples: [Float], time: Double), through ear: inout Ear) {
        // macOS lets nothing but silence through until you allow it.
        if !store.settings.hearsApps, heard.samples.contains(where: { $0 != 0 }) {
            store.settings.hearsApps = true
        }
        ear.tracker.hear(heard.samples, at: heard.time)
        guard let beat = ear.tracker.beat else {
            return dance.turn(to: .idle, at: .now)
        }
        let ago = Double(AudioConvertHostTimeToNanos(AudioGetCurrentHostTime())) / 1e9 - beat.time
        dance.turn(to: .following(period: beat.period, beat: .now - ago + rooms.slowestLatency), at: .now)
    }

    /// An engine to listen through, and how far that got.
    @MainActor
    struct Ear {
        let engine: UnisonEngine
        /// Whether it runs only to listen.
        let isOwn: Bool
        /// Kept for as long as the engine listens through it.
        private let tap: SystemAudioTap?
        fileprivate var tracker: BeatTracker
        private var heardUpTo: Int?

        init(engine: UnisonEngine, isOwn: Bool, tap: SystemAudioTap? = nil) {
            self.engine = engine
            self.isOwn = isOwn
            self.tap = tap
            tracker = BeatTracker(sampleRate: engine.sampleRate)
        }

        /// Listens beside what the Mac plays, which takes nothing over and plays nothing.
        static func overhearing(_ output: AudioDevice) throws -> Ear {
            let tap = try SystemAudioTap.overhearing()
            let engine = try UnisonEngine(outputs: [output], taps: [tap])
            engine.apply(delays: [:], gains: [output.uid: 0])
            try engine.start()
            return Ear(engine: engine, isOwn: true, tap: tap)
        }

        /// What played since the last time, and when it did.
        mutating func listen() -> (samples: [Float], time: Double)? {
            guard let heard = engine.program(since: heardUpTo) else {
                return nil
            }
            heardUpTo = heard.end
            return (heard.samples, heard.time)
        }
    }
}
