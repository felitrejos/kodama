/// Times a knock on several speakers by when each is heard rather than when it's sent.
public enum KnockPlan {
    /// - Parameters:
    ///   - offsets: How long after the earliest possible moment each should be heard, in
    ///     seconds. Those left out are heard right then, together.
    ///   - reported: The latency each speaker reports for itself, in seconds.
    ///   - measured: How long each speaker the microphone heard took. That includes the
    ///     microphone's own delay, so only the differences count.
    /// - Returns: When to send each speaker its knock, never negative, and how long after now
    ///   that earliest moment is.
    public static func sends<Key: Hashable>(
        heardAt offsets: [Key: Double], reported: [Key: Double], measured: [Key: Double]
    ) -> (sends: [Key: Double], latency: Double) {
        var latencies = reported
        if let slowest = measured.max(by: { $0.value < $1.value }), let itsReport = reported[slowest.key] {
            latencies.merge(measured.mapValues { itsReport + $0 - slowest.value }) { $1 }
        }
        let latency = latencies.values.max() ?? 0
        let sends = latencies.map { ($0.key, (offsets[$0.key] ?? 0) + latency - $0.value) }
        return (Dictionary(uniqueKeysWithValues: sends), latency)
    }
}
