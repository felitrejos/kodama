/// Who plays, and how loud, while one exact set of speakers is connected: your desk, the
/// living room, just the Mac.
struct Setup: Codable, Equatable {
    /// Every connected speaker's UID, hidden ones included.
    let connected: Set<String>
    let ticks: Set<String>
    /// How loud each speaker that played was, by UID.
    let volumes: [String: Float]
}
