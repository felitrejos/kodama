import Foundation

/// Asks other apps things in AppleScript, without holding Kodama up.
enum AppleScript {
    static func run(_ script: String, _ arguments: [String] = []) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try wait(for: script, arguments) })
            }
        }
    }

    private static func wait(for script: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", script] + arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        // Read before it ends: an album cover is more than a pipe holds.
        let said = output.fileHandleForReading.readDataToEndOfFile()
        let failure = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw failure.contains("-1743") ? MusicRemote.Failure.denied : .failed(failure)
        }
        return String(decoding: said, as: UTF8.self)
    }
}
