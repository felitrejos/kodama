import KodamaCore
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AlignmentTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch

    @Test func whatAListenAsksForIsPlayedThenSaved() {
        let model = PreviewData.model()
        model.store.settings.alignments = []
        model.alignment.apply(.move(["speakers": 0.012, "klipsch": 0], isUnlikeLastTime: false))
        #expect(model.rooms.delays == ["speakers": 0.012, "klipsch": 0])
        #expect(model.store.settings.alignments.isEmpty, "They may still be moving")
        #expect(model.alignment.lastSyncCheck?.corrections["speakers"] == 0.012)

        model.alignment.apply(.keep(settling: [:]))
        #expect(model.store.settings.alignments.first?.drifts == ["speakers": 0.012, "klipsch": 0])
        #expect(model.rooms.delays == ["speakers": 0.012, "klipsch": 0])
        #expect(!model.rooms.needsCalibration)
    }

    @Test func aDropoutOrAStartUnlikeTheLastLeavesSpeakersWhereTheyAre() async throws {
        let model = PreviewData.model()
        let curve = try #require(SettlingCurve([.init(time: 30, latency: 0.19), .init(time: 90, latency: 0.23)]))
        model.rooms.keepInStep(settling: ["klipsch": curve])
        for interrupt in [model.alignment.listenSoon, { model.alignment.apply(.move(["klipsch": 0, "speakers": 0], isUnlikeLastTime: true)) }] {
            model.alignment.follow([speakers, klipsch])
            while model.rooms.delay(for: klipsch) == 0 {
                try await Task.sleep(for: .milliseconds(20))
            }
            interrupt()
            model.rooms.makeUp(for: [:])
            #expect(abs(model.rooms.delay(for: klipsch)! - 0.04) < 1e-9)
        }
    }
}
