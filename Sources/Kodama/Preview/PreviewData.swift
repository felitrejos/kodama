import CoreAudio
import Foundation

/// Sample speakers and apps for SwiftUI previews and screenshots.
@MainActor
enum PreviewData {
    static let speakers = AudioDevice(id: 1, uid: "speakers", name: "MacBook Pro Speakers", transport: .builtIn, outputChannels: 2, inputChannels: 0)
    static let klipsch = AudioDevice(id: 2, uid: "klipsch", name: "Klipsch KD-400", transport: .bluetooth, outputChannels: 2, inputChannels: 0)
    static let airPods = AudioDevice(id: 3, uid: "airpods", name: "AirPods Pro", transport: .bluetooth, outputChannels: 2, inputChannels: 1)
    static let airPodsMax = AudioDevice(id: 5, uid: "airpodsmax", name: "AirPods Max", transport: .bluetooth, outputChannels: 2, inputChannels: 1)
    static let kodamaOutput = AudioDevice(id: 9, uid: KodamaOutput.deviceUID, name: "Kodama", transport: .other, outputChannels: 2, inputChannels: 0)
    static let display = AudioDevice(
        id: 4, uid: "display", name: "LG UltraFine", transport: .display, outputChannels: 2, inputChannels: 0, hasOwnVolume: false, hasOwnMute: false)

    /// Apple Music playing on the Mac and a HomePod, with a TV it could play to.
    static let music = MusicRemote(isRunning: { true }, send: { _ in
        MusicRemote.Status(isPlaying: true, speakers: [
            MusicSpeaker(id: "mac", name: "MacBook Pro", kind: .computer, isSelected: true, volume: 40),
            MusicSpeaker(id: "homepod", name: "Bedroom", kind: .homePod, isSelected: true, volume: 35),
            MusicSpeaker(id: "tv", name: "Living room", kind: .tv, isSelected: false, volume: 20),
        ])
    })

    static func app(_ name: String, at path: String, processes: [AudioObjectID], playing: Bool) -> AudioApp {
        AudioApp(id: name, name: name, bundleURL: URL(filePath: path), processes: processes, isPlaying: playing)
    }

    static let apps = [
        app("Music", at: "/System/Applications/Music.app", processes: [101], playing: true),
        app("Dia", at: "/Applications/Dia.app", processes: [102, 103], playing: true),
        app("Discord", at: "/Applications/Discord.app", processes: [104], playing: true),
        app("Zoom", at: "/Applications/zoom.us.app", processes: [105], playing: false),
    ]

    static var settings: KodamaSettings {
        var settings = KodamaSettings()
        settings.ticks = ["speakers", "klipsch"]
        settings.lastTogether = settings.ticks
        var aligned = SpeakerSet(speakers: settings.ticks)
        aligned.measurements = [
            "speakers": Measurement(latency: 0.2685, spread: 0),
            "klipsch": Measurement(latency: 0.2496, spread: 0.0002),
        ]
        aligned.calibratedAt = .now.addingTimeInterval(-2 * 86_400)
        settings.alignments = [aligned]
        settings.hiddenOutputs = ["display"]
        settings.appVolumes = ["Dia": 0.45, "Discord": 0.8, "Music": 0.7]
        settings.mutedApps = ["Discord"]
        settings.appRoutes = ["Zoom": "airpods"]
        return settings
    }

    /// The sample panel with `ticks` playing, and the Mac playing where they say.
    static func model(ticks: Set<String> = ["speakers", "klipsch"], kodamaOutputStatus: KodamaOutput.Status = .unavailable, hiddenApps: Set<String> = []) -> KodamaModel {
        var settings = settings
        settings.ticks = ticks
        settings.hiddenApps = hiddenApps
        let outputs = [speakers, klipsch, airPods, airPodsMax, display]
        let model = KodamaModel(previewOutputs: outputs, apps: apps, settings: settings, defaultOutputID: nil, kodamaOutputStatus: kodamaOutputStatus)
        model.rooms.startUp()
        return model
    }
}
