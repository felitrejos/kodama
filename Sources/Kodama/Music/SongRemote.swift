import AppKit
import KodamaCore

/// The apps whose songs spirits dance to, by bundle ID.
enum Player: String, CaseIterable, Sendable {
    case music = "com.apple.Music"
    case spotify = "com.spotify.client"

    /// What it tells every app when a song starts or stops.
    var news: Notification.Name {
        switch self {
        case .music: Notification.Name("com.apple.Music.playerInfo")
        case .spotify: Notification.Name("com.spotify.client.PlaybackStateChanged")
        }
    }
}

/// How Kodama asks Apple Music and Spotify about the song they play.
struct SongRemote: Sendable {
    /// The song playing now, by the player's own ID.
    var ask: @Sendable (Player) async throws -> String?
    /// The colours of its cover.
    var colors: @Sendable (Player) async throws -> [AlbumColor]

    /// Talks to nobody, for previews and tests.
    static let silent = SongRemote(ask: { _ in nil }, colors: { _ in [] })

    static let live = SongRemote { player in
        let song = try await AppleScript.run(script(for: player, player == .music ? "persistent ID of current track" : "id of current track"))
            .trimmingCharacters(in: .newlines)
        return song.isEmpty ? nil : song
    } colors: { player in
        try await colors(ofCover: cover(from: player))
    }

    /// Talking to an app opens it, so a closed one isn't talked to.
    private static func script(for player: Player, _ wanted: String) -> String {
        """
        if application id "\(player.rawValue)" is not running then return ""
        with timeout of 10 seconds
            tell application id "\(player.rawValue)"
                if player state is not playing then return ""
                return \(wanted)
            end tell
        end timeout
        """
    }

    private static func cover(from player: Player) async throws -> Data {
        switch player {
        case .music:
            return try data(from: await AppleScript.run(script(for: player, "raw data of artwork 1 of current track")))
        case .spotify:
            let address = try await AppleScript.run(script(for: player, "artwork url of current track")).trimmingCharacters(in: .newlines)
            guard let url = URL(string: address), url.scheme == "https" else {
                throw MusicRemote.Failure.failed("Spotify has no cover for its song.")
            }
            return try await URLSession.shared.data(from: url).0
        }
    }

    /// Reads data as AppleScript writes it: «data tdtaFFD8…», with the kind before the bytes.
    static func data(from said: String) throws -> Data {
        guard let start = said.range(of: "«data "), let end = said.range(of: "»") else {
            throw MusicRemote.Failure.failed("Music has no cover for its song.")
        }
        let digits = Array(said[start.upperBound..<end.lowerBound].utf8.dropFirst(4))
        return Data(stride(from: 0, to: digits.count - 1, by: 2).compactMap { index in
            UInt8(String(decoding: digits[index...index + 1], as: UTF8.self), radix: 16)
        })
    }

    static func colors(ofCover data: Data) throws -> [AlbumColor] {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 48] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            throw MusicRemote.Failure.failed("The cover isn't a picture.")
        }
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(
                data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return AlbumColor.standingOut(in: pixels)
    }
}
