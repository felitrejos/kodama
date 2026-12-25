import AppKit

/// Something Apple Music can play to: this Mac, or a speaker it reaches by itself.
struct MusicSpeaker: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable {
        case computer, homePod = "HomePod", tv = "TV", appleTV = "Apple TV", airPlay = "AirPlay device", airPortExpress = "AirPort Express"
        case bluetooth = "Bluetooth device", unknown
    }

    /// Stays the same between connections.
    let id: String
    let name: String
    let kind: Kind
    var isSelected: Bool
    /// From 0 to 100.
    var volume: Int

    /// Whether Music reaches it over the network. Kodama lists the others itself.
    var isAirPlay: Bool {
        switch kind {
        case .homePod, .tv, .appleTV, .airPlay, .airPortExpress: true
        case .computer, .bluetooth, .unknown: false
        }
    }

    var symbolName: String {
        switch kind {
        case .homePod: "homepod.fill"
        case .tv: "tv"
        case .appleTV: "appletv.fill"
        case .airPortExpress: "airport.express"
        default: "hifispeaker.fill"
        }
    }

    var spirit: SpiritShape {
        switch kind {
        case .homePod: .bookshelf
        case .tv, .appleTV: .display
        default: SpiritShape(named: name, uid: id)
        }
    }
}

/// How Kodama talks to Apple Music, which plays to AirPlay speakers in sync by itself.
struct MusicRemote: Sendable {
    struct Status: Equatable, Sendable {
        var isPlaying: Bool
        var speakers: [MusicSpeaker]
    }

    enum Change: Equatable, Sendable {
        case select(id: String, Bool)
        case volume(id: String, Int)
    }

    enum Failure: Error, Equatable {
        /// You haven't let Kodama control Music.
        case denied
        case closed
        case failed(String)
    }

    var isRunning: @MainActor @Sendable () -> Bool
    /// Makes a change, if there is one, and returns how things stand after it.
    var send: @Sendable (Change?) async throws -> Status

    /// Talks to nobody, for previews and tests.
    static let closed = MusicRemote(isRunning: { false }, send: { _ in Status(isPlaying: false, speakers: []) })

    static let live = MusicRemote(
        isRunning: { !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty },
        send: { try Status(try await run(arguments(for: $0))) })

    private static func arguments(for change: Change?) -> [String] {
        switch change {
        case .select(let id, let isOn): ["select", id, isOn ? "on" : "off"]
        case .volume(let id, let volume): ["volume", id, String(volume)]
        case nil: []
        }
    }

    /// Talking to an app opens it, so a closed Music isn't talked to. It sometimes refuses to
    /// add a speaker the first time, so it's asked until it did.
    private static let script = """
        on run argv
            if application id "com.apple.Music" is not running then return "closed"
            with timeout of 10 seconds
                tell application id "com.apple.Music"
                    if (count of argv) is 3 then
                        set speaker to first AirPlay device whose persistent ID is (item 2 of argv)
                        if item 1 of argv is "volume" then
                            set sound volume of speaker to (item 3 of argv) as integer
                        else
                            set wanted to (item 3 of argv) is "on"
                            repeat 4 times
                                try
                                    set selected of speaker to wanted
                                end try
                                if selected of speaker is wanted then exit repeat
                                delay 0.5
                            end repeat
                        end if
                    end if
                    set found to (player state as text) & linefeed
                    repeat with speaker in (get every AirPlay device)
                        set found to found & (persistent ID of speaker) & tab & (kind of speaker as text) & tab & (selected of speaker) & tab & (sound volume of speaker) & tab & (name of speaker) & linefeed
                    end repeat
                    return found
                end tell
            end timeout
        end run
        """

    private static func run(_ arguments: [String]) async throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", script] + arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { process in
                let said = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                let failure = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                if process.terminationStatus == 0 {
                    continuation.resume(returning: said)
                } else {
                    continuation.resume(throwing: failure.contains("-1743") ? Failure.denied : .failed(failure))
                }
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }
}

extension MusicRemote.Status {
    /// Reads what the script says: whether Music plays, then a line for each speaker.
    init(_ said: String) throws {
        var lines = said.split(whereSeparator: \.isNewline)
        guard !lines.isEmpty else {
            throw MusicRemote.Failure.failed("Music said nothing.")
        }
        let state = lines.removeFirst()
        guard state != "closed" else {
            throw MusicRemote.Failure.closed
        }
        isPlaying = state == "playing"
        speakers = try lines.map { line in
            let fields = line.split(separator: "\t", maxSplits: 4, omittingEmptySubsequences: false)
            guard fields.count == 5, let volume = Int(fields[3]) else {
                throw MusicRemote.Failure.failed("Music described a speaker as \"\(line)\".")
            }
            return MusicSpeaker(
                id: String(fields[0]), name: String(fields[4]), kind: MusicSpeaker.Kind(rawValue: String(fields[1])) ?? .unknown,
                isSelected: fields[2] == "true", volume: volume)
        }
    }
}
