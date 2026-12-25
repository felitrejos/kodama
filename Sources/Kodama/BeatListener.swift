import CoreAudio
import KodamaCore
import Observation

/// Finds the beat of the song that's playing while the menu is open, and has the spirits dance.
@MainActor
@Observable
final class BeatListener {
    /// How the spirits of the Mac's speakers dance, and those of Music's AirPlay speakers.
    private(set) var onMac = Dance()
    private(set) var onAirPlay = Dance()

    @ObservationIgnored private let devices: Devices
    @ObservationIgnored private let rooms: Rooms
    @ObservationIgnored private let mixer: Mixer
    @ObservationIgnored private let music: MusicSpeakers
    @ObservationIgnored private let nowPlaying: NowPlaying
    @ObservationIgnored private let engines: Engines
    @ObservationIgnored private let overhear: @MainActor (AudioDevice) throws -> Ear
    @ObservationIgnored private var listening: Task<Void, Never>?
    private static let interval: Duration = .seconds(1)

    init(devices: Devices, rooms: Rooms, mixer: Mixer, music: MusicSpeakers, nowPlaying: NowPlaying, engines: Engines, overhear: @escaping @MainActor (AudioDevice) throws -> Ear = Ear.overhearing) {
        self.devices = devices
        self.rooms = rooms
        self.mixer = mixer
        self.music = music
        self.nowPlaying = nowPlaying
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
            if !nowPlaying.isOnMac {
                ear = nil
            } else if let engine = engines.programEngine {
                if ear?.engine !== engine {
                    ear = Ear(engine: engine, isOwn: false)
                }
            } else if let output = devices.defaultOutput, ear?.isOwn != true || ear?.engine.outputs.first != output {
                // The first time, macOS asks whether Kodama may.
                ear = try? overhear(output)
            }
            if let heard = ear?.listen() {
                ear?.tracker.hear(heard.samples, at: heard.time)
            }
            dance(to: ear?.tracker.beat, at: .now)
            try? await Task.sleep(for: Self.interval)
        }
        dance(to: nil, at: .now)
    }

    /// - Parameter beat: The song's, if it can be heard.
    func dance(to beat: Beat?, at time: Date) {
        let groove = beat.map { beat in
            let ago = Double(AudioConvertHostTimeToNanos(AudioGetCurrentHostTime())) / 1e9 - beat.time
            return Groove.following(period: beat.period, beat: time - ago + rooms.slowestLatency, energy: beat.energy)
        } ?? .free
        onMac.turn(to: nowPlaying.isOnMac ? groove : .resting, at: time)
        onAirPlay.turn(to: nowPlaying.isOnAirPlay ? groove : .resting, at: time)
    }

    /// Whether you hear anything from the Mac, a song or not.
    var isMacPlaying: Bool {
        mixer.apps.contains(where: \.isPlaying) || music.playsOnMac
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
