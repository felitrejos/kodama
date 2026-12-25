/// Tells a speaker that connects from one whose link only blinked.
struct Returns {
    /// A speaker gone for less than this never really left.
    static let absence: Duration = .seconds(60)
    /// Everything reconnects as the Mac wakes, which is no news.
    static let waking: Duration = .seconds(15)

    private var here: Set<String>
    private var left: [String: ContinuousClock.Instant] = [:]
    private var woke: ContinuousClock.Instant?

    init(here: Set<String>) {
        self.here = here
    }

    /// Takes the UIDs of what's connected now, and returns those worth greeting.
    mutating func follow(_ connected: Set<String>, at now: ContinuousClock.Instant) -> Set<String> {
        for uid in here.subtracting(connected) {
            left[uid] = now
        }
        let arrived = connected.subtracting(here).filter { uid in left[uid].map { now - $0 >= Self.absence } ?? true }
        here = connected
        return woke.map { now - $0 < Self.waking } == true ? [] : arrived
    }

    mutating func wake(at now: ContinuousClock.Instant) {
        woke = now
    }
}
