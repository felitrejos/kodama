import KodamaCore
import Testing

@Suite struct KnockPlanTests {
    @Test func everySpeakerIsHeardTogetherWhateverItsLatency() {
        let (sends, latency) = KnockPlan.sends(heardAt: [:], reported: ["mac": 0.02, "airpods": 0.18], measured: [:])
        #expect(latency == 0.18)
        #expect(abs(sends["mac"]! - 0.16) < 1e-9)
        #expect(sends["airpods"] == 0)
    }

    @Test func whatWasMeasuredBeatsWhatASpeakerReports() {
        // Heard 0.12 s apart though they report 0.05, through a microphone 0.1 s behind.
        let (sends, _) = KnockPlan.sends(heardAt: [:], reported: ["mac": 0.1, "klipsch": 0.15, "airpods": 0.18], measured: ["mac": 0.13, "klipsch": 0.25])
        #expect(abs(sends["mac"]! - sends["klipsch"]! - 0.12) < 1e-9)
        #expect(abs(sends["klipsch"]! - sends["airpods"]! - 0.03) < 1e-9)
    }

    @Test func anEchoKeepsItsGaps() {
        let (sends, latency) = KnockPlan.sends(heardAt: ["mac": 0, "airpods": 0.17], reported: ["mac": 0.02, "airpods": 0.18], measured: [:])
        #expect(abs(sends["mac"]! + 0.02 - latency) < 1e-9)
        #expect(abs(sends["airpods"]! + 0.18 - latency - 0.17) < 1e-9)
    }
}
