/// What to do about speakers heard at different times.
public enum SyncCheck {
    /// Nobody hears two speakers this close together as two.
    public static let unheard = 0.005
    /// Speakers whose links report the wrong delay can be this far apart. Anything bigger is
    /// a bad listen.
    public static let largestCorrection = 0.3

    /// How much later each speaker has to play to land with the latest one, or nil when they're
    /// too far apart to believe.
    /// - Parameter arrivals: When each speaker was heard, in seconds.
    public static func corrections<Key: Hashable>(for arrivals: [Key: Double]) -> [Key: Double]? {
        guard let latest = arrivals.values.max() else {
            return nil
        }
        let corrections = arrivals.mapValues { latest - $0 }
        return corrections.values.allSatisfy { $0 <= largestCorrection } ? corrections : nil
    }
}
