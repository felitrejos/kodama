import AppKit
import KodamaCore
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct NowPlayingTests {
    private let red = AlbumColor(hue: 0, saturation: 0.8, brightness: 0.98)

    private func model(playing: [Player], songs: SongRemote) -> KodamaModel {
        let apps = playing.map { AudioApp(id: $0.rawValue, name: $0.rawValue, bundleURL: nil, processes: [7], isPlaying: true) }
        return KodamaModel(previewOutputs: [PreviewData.speakers], apps: apps, settings: KodamaSettings(), defaultOutputID: PreviewData.speakers.id, songs: songs)
    }

    @Test func itAsksOnlyAnAppThatPlays() async throws {
        let asked = Asked()
        let model = model(playing: [.spotify], songs: SongRemote(ask: { await asked.ask($0) }, colors: { _ in [] }))
        model.nowPlaying.setWatches(true)
        while model.nowPlaying.song == nil {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(await asked.players == [.spotify], "Asking Music would bring up a question for nothing")
        #expect(model.nowPlaying.isOnMac && !model.nowPlaying.isOnAirPlay)
        model.nowPlaying.setWatches(false)
        #expect(model.nowPlaying.song == nil)
    }

    @Test func closingTheMenuAsksNoFurther() async throws {
        let asked = Asked(holds: true)
        let model = model(playing: Player.allCases, songs: SongRemote(ask: { await asked.ask($0) }, colors: { _ in [] }))
        model.nowPlaying.setWatches(true)
        while await asked.players.isEmpty {
            try await Task.sleep(for: .milliseconds(5))
        }
        model.nowPlaying.setWatches(false)
        await asked.letGo()
        try await Task.sleep(for: .milliseconds(100))
        #expect(await asked.players == [.music])
    }

    @Test func aSongKeepsItsColorsUntilTheNext() async {
        let covers = Covers()
        let model = model(playing: [.music], songs: SongRemote(ask: { _ in await covers.song }, colors: { [red] _ in await covers.take(red) }))
        await model.nowPlaying.look(at: [.music])
        await model.nowPlaying.look(at: [.music])
        #expect(model.nowPlaying.song?.colors == [red])
        #expect(await covers.taken == 1)
        await covers.play("next")
        await model.nowPlaying.look(at: [.music])
        #expect(await covers.taken == 2)
    }

    @Test func aSkippedSongsColorsDontReachTheNext() async throws {
        let blue = AlbumColor(hue: 0.6, saturation: 0.8, brightness: 0.98)
        let slow = SlowCovers()
        let model = model(playing: [.music], songs: SongRemote(ask: { _ in await slow.ask() }, colors: { [red] _ in await slow.colors([red], [blue]) }))
        model.nowPlaying.hear(from: .music, plays: true)
        while await !slow.isHolding {
            try await Task.sleep(for: .milliseconds(5))
        }
        model.nowPlaying.hear(from: .music, plays: true)
        while model.nowPlaying.song?.colors != [blue] {
            try await Task.sleep(for: .milliseconds(5))
        }
        await slow.letGo()
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.nowPlaying.song == NowPlaying.Song(player: .music, id: "2", colors: [blue]))
    }

    @Test func aCoverThatComesLateIsAskedForAgain() async {
        let covers = Covers()
        let model = model(playing: [.music], songs: SongRemote(ask: { _ in "song" }, colors: { [red] _ in
            let colors = await covers.take(red)
            if await covers.taken == 1 {
                throw MusicRemote.Failure.failed("Not yet.")
            }
            return colors
        }))
        await model.nowPlaying.look(at: [.music])
        #expect(model.nowPlaying.song?.colors == [red])
    }

    @Test func whenOnePlayerStopsTheOtherIsHeard() async throws {
        let model = model(playing: [.music, .spotify], songs: SongRemote(ask: { $0.rawValue }, colors: { _ in [] }))
        for (player, plays, heard) in [(Player.spotify, true, Player.spotify), (.spotify, false, .music), (.music, false, .spotify)] {
            model.nowPlaying.hear(from: player, plays: plays)
            while model.nowPlaying.song?.player != heard {
                try await Task.sleep(for: .milliseconds(5))
            }
        }
    }

    @Test func theCoverMusicSendsGivesItsColors() throws {
        let context = try #require(CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0.8, green: 0.1, blue: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 64))
        context.setFillColor(CGColor(srgbRed: 0.1, green: 0.1, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 40, y: 0, width: 24, height: 64))
        let png = try #require(NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:]))
        let said = "«data tdta" + png.map { String(format: "%02X", $0) }.joined() + "»\n"
        #expect(try SongRemote.data(from: said) == png)
        let colors = try SongRemote.colors(ofCover: SongRemote.data(from: said))
        try #require(colors.count == 2, "\(colors)")
        #expect(min(colors[0].hue, 1 - colors[0].hue) < 0.03 && abs(colors[1].hue - 0.667) < 0.04, "Red, then blue")
        #expect(throws: (any Error).self) { try SongRemote.data(from: "missing value") }
    }

    @Test func aBlackAndWhiteCoverHasNoColors() {
        let grey: [UInt8] = (UInt8.min...UInt8.max).flatMap { [$0, $0, $0, 255] as [UInt8] }
        #expect(AlbumColor.standingOut(in: grey).isEmpty)
    }

    private actor Asked {
        private(set) var players: [Player] = []
        private let holds: Bool
        private var held: CheckedContinuation<Void, Never>?

        init(holds: Bool = false) {
            self.holds = holds
        }

        /// Finds no song when it's held, once it's let go.
        func ask(_ player: Player) async -> String? {
            players.append(player)
            guard holds else {
                return "song"
            }
            await withCheckedContinuation { held = $0 }
            return nil
        }

        func letGo() {
            held?.resume()
        }
    }

    /// Holds on to the first song's cover until it's told to let go.
    private actor SlowCovers {
        private var songs = 0
        private var held: CheckedContinuation<Void, Never>?

        var isHolding: Bool {
            held != nil
        }

        func ask() -> String {
            songs += 1
            return "\(songs)"
        }

        func colors(_ first: [AlbumColor], _ next: [AlbumColor]) async -> [AlbumColor] {
            guard songs == 1 else {
                return next
            }
            await withCheckedContinuation { held = $0 }
            return first
        }

        func letGo() {
            held?.resume()
        }
    }

    private actor Covers {
        private(set) var song = "first"
        private(set) var taken = 0

        func play(_ song: String) {
            self.song = song
        }

        func take(_ color: AlbumColor) -> [AlbumColor] {
            taken += 1
            return [color]
        }
    }
}
