import CoreAudio
import Foundation

/// A Core Audio process tap. Except while Kodama only overhears, it mutes what it captures: apps
/// keep playing, but nothing they play reaches the speakers directly, and Kodama replays it
/// through every output with its own delay. Destroying the tap, or Kodama quitting, unmutes
/// them again.
///
/// Kodama runs one global tap for everything at full volume, plus one tap per app whose volume
/// you changed. The global tap excludes those apps, so each sound is captured exactly once.
final class SystemAudioTap {
    let id: AudioObjectID
    let uid: String

    /// Everything the Mac plays, except Kodama and `excluded`.
    static func everything(excluding excluded: [AudioObjectID] = []) throws -> SystemAudioTap {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: try ownProcessList() + excluded)
        description.muteBehavior = .muted
        return try SystemAudioTap(description: description, name: "Kodama system audio")
    }

    /// Everything the Mac plays, except Kodama, left to play as it does.
    static func overhearing() throws -> SystemAudioTap {
        try SystemAudioTap(description: overhearing(allBut: ownProcessList()), name: "Kodama beat")
    }

    static func overhearing(allBut excluded: [AudioObjectID]) -> CATapDescription {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: excluded)
        description.muteBehavior = .unmuted
        return description
    }

    /// Only what these processes play, mixed to stereo.
    static func app(_ processes: [AudioObjectID], name: String) throws -> SystemAudioTap {
        let description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.muteBehavior = .muted
        return try SystemAudioTap(description: description, name: "Kodama \(name)")
    }

    private init(description: CATapDescription, name: String) throws {
        description.name = name
        description.isPrivate = true

        var tapID = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateProcessTap(description, &tapID), "Creating the \(name) tap")
        id = tapID
        uid = description.uuid.uuidString
    }

    deinit {
        AudioHardwareDestroyProcessTap(id)
    }

    /// Kodama's own process, so the global tap never captures what Kodama plays.
    private static func ownProcessList() throws -> [AudioObjectID] {
        let object = try processObject(for: ProcessInfo.processInfo.processIdentifier)
        // Without the exclusion the global tap would capture Kodama's own output and feed it
        // back forever, so refuse rather than guess.
        guard object != kAudioObjectUnknown else {
            throw AudioError(operation: "Finding Kodama's own audio process", status: kAudioHardwareBadObjectError)
        }
        return [object]
    }

    static func processObject(for pid: pid_t) throws -> AudioObjectID {
        var address = AudioObjectID.address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var pid = pid
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(
            AudioObjectGetPropertyData(.system, &address, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object),
            "Finding an audio process")
        return object
    }
}
