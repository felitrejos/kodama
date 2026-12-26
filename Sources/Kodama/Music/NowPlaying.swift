import Foundation
import KodamaCore
import Observation

/// The song Apple Music or Spotify plays, while the menu is open.
@MainActor
@Observable
final class NowPlaying {
    struct Song: Equatable {
        let player: Player
        let id: String
        /// The colours of its cover, none until they're known.
        var colors: [AlbumColor] = []
    }

    private(set) var song: Song?

    @ObservationIgnored private let mixer: Mixer
    @ObservationIgnored private let music: MusicSpeakers
    @ObservationIgnored private let remote: SongRemote
    @ObservationIgnored private var news: News?
    @ObservationIgnored private var looking: Task<Void, Never>?
    /// The last song with a cover, for the next time the menu opens.
    @ObservationIgnored private var last: Song?

    init(mixer: Mixer, music: MusicSpeakers, remote: SongRemote) {
        self.mixer = mixer
        self.music = music
        self.remote = remote
    }

    /// Whether you hear the song from the Mac. While Music plays to AirPlay speakers, macOS plays
    /// its part on the Mac for it.
    var isOnMac: Bool {
        guard let player = song?.player else {
            return false
        }
        return isPlaying(player) || player == .music && music.playsOnMac
    }

    /// Whether you hear the song from AirPlay speakers in Music.
    var isOnAirPlay: Bool {
        song?.player == .music && music.isPlaying
    }

    func setWatches(_ watches: Bool) {
        looking?.cancel()
        guard watches else {
            news = nil
            song = nil
            return
        }
        news = News { [weak self] in self?.hear(from: $0, plays: $1) }
        look(at: playing)
    }

    /// The one that just started comes first, and one that stopped may leave the other playing.
    func hear(from player: Player, plays: Bool) {
        look(at: (plays ? [player] : []) + playing.filter { $0 != player })
    }

    /// macOS asks you before Kodama may talk to an app, so only ones that play are talked to.
    private var playing: [Player] {
        Player.allCases.filter { isPlaying($0) || $0 == .music && music.isOn }
    }

    private func look(at players: [Player]) {
        looking?.cancel()
        looking = Task {
            await look(at: players)
        }
    }

    /// Finds out which of them plays a song, and then the song's colours.
    func look(at players: [Player]) async {
        var found: Song?
        for player in players where found == nil && !Task.isCancelled {
            found = (try? await remote.ask(player)).flatMap { id in id.map { Song(player: player, id: $0) } }
        }
        guard !Task.isCancelled else {
            return
        }
        if let found, last?.player == found.player, last?.id == found.id {
            song = last
            return
        }
        song = found
        guard let found else {
            return
        }
        // Music takes a moment to have the cover of a song that just began.
        for wait in [Duration.zero, .seconds(1.5)] {
            guard (try? await Task.sleep(for: wait)) != nil else {
                return
            }
            let colors = try? await remote.colors(found.player)
            guard !Task.isCancelled else {
                return
            }
            if let colors {
                song?.colors = colors
                last = song
                return
            }
        }
    }

    private func isPlaying(_ player: Player) -> Bool {
        mixer.apps.contains { $0.id == player.rawValue && $0.isPlaying }
    }
}

/// Hears from the players when a song starts or stops, also while Kodama isn't the active app.
private final class News: NSObject {
    private let heard: @MainActor (Player, Bool) -> Void

    init(heard: @escaping @MainActor (Player, Bool) -> Void) {
        self.heard = heard
        super.init()
        for player in Player.allCases {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(hear), name: player.news, object: nil, suspensionBehavior: .deliverImmediately)
        }
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func hear(_ notification: Notification) {
        guard let player = Player.allCases.first(where: { $0.news == notification.name }) else {
            return
        }
        let plays = notification.userInfo?["Player State"] as? String == "Playing"
        MainActor.assumeIsolated { [heard] in
            heard(player, plays)
        }
    }
}
