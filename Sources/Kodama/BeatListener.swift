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
    @ObservationIgnored private let engines: Engines
    @ObservationIgnored private var listening: Task<Void, Never>?
    private static let interval: Duration = .seconds(1)

    init(store: SettingsStore, devices: Devices, rooms: Rooms, engines: Engines) {
        self.store = store
        self.devices = devices
        self.rooms = rooms
        self.engines = engines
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
            } else if ear == nil || ear?.isOwn == false || ear?.engine.outputs.first?.id != devices.defaultOutputID {
                ear = overhearing()
            }
            if let heard = ear?.listen() {
                hear(heard, through: &ear!)
            }
            try? await Task.sleep(for: Self.interval)
        }
        dance.turn(to: .idle, at: .now)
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

    /// Listens beside what the Mac plays by itself, which takes nothing over and plays nothing.
    /// Only once macOS is known to allow it, so opening the menu never brings up its question.
    private func overhearing() -> Ear? {
        guard store.settings.hearsApps, let output = devices.defaultOutput,
            let tap = try? SystemAudioTap.overhearing(),
            let engine = try? UnisonEngine(outputs: [output], taps: [tap])
        else {
            return nil
        }
        engine.apply(delays: [:], gains: [output.uid: 0])
        guard (try? engine.start()) != nil else {
            return nil
        }
        return Ear(engine: engine, isOwn: true, tap: tap)
    }

    /// An engine to listen through, and how far that got.
    @MainActor
    private struct Ear {
        let engine: UnisonEngine
        /// Whether it runs only to listen.
        let isOwn: Bool
        /// Kept for as long as the engine listens through it.
        private let tap: SystemAudioTap?
        var tracker: BeatTracker
        private var heardUpTo: Int?

        init(engine: UnisonEngine, isOwn: Bool, tap: SystemAudioTap? = nil) {
            self.engine = engine
            self.isOwn = isOwn
            self.tap = tap
            tracker = BeatTracker(sampleRate: engine.sampleRate)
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
