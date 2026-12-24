/// What an action changed that the rest of Kodama has to catch up with.
enum AudioChange {
    /// Which engines run, which speakers they play, or which apps they capture.
    case engines
    /// Delays and volumes inside the running engines.
    case mix
}
