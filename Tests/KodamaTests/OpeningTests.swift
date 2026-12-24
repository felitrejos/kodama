import Testing

/// Stands in for the speakers: says when each is heard, and notes what was asked of it.
final class QuietSound: OpeningSound {
    var arrivals = ["speakers": 0.21, "klipsch": 0.29, "display": 0.24]
    var canListen = true
    private(set) var knocks: [[String: Double]] = []
    private(set) var hasEnded = false

    func knock(on output: AudioDevice) {
        knocks.append([output.uid: 0])
    }

    func knockOnAll(heardAt offsets: [String: Double]) -> Double {
        knocks.append(offsets)
        return 0.2
    }

    func listen(hearing: @escaping (AudioDevice) -> Void) async -> [String: Double] {
        arrivals
    }

    func end() {
        hasEnded = true
    }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct OpeningTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch
    private let airPods = PreviewData.airPods

    @Test func theStoryRunsFromOneKnockToTheMenuBar() async throws {
        let sound = QuietSound()
        let opening = Opening(outputs: [speakers, klipsch, airPods], sound: sound)
        var hasEnded = false
        opening.ended = { hasEnded = true }

        arrive(opening)
        #expect(opening.step == .alone)
        opening.knock(on: "speakers")
        play(opening, 6)
        #expect(opening.step == .gathered)
        #expect(opening.actors.allSatisfy { $0.isHome })

        opening.knock(on: "klipsch")
        #expect(sound.knocks.last?["klipsch"] == 0, "The echo starts where you knocked")
        #expect(Set(try #require(sound.knocks.last).values).count == 3, "No two answer together")
        play(opening, 3)
        #expect(opening.step == .echoed)

        opening.lineUp()
        while opening.step == .listening {
            await Task.yield()
        }
        #expect(try abs(#require(opening.lateness["klipsch"]) - 0.08) < 1e-9)
        #expect(opening.lateness["airpods"] == nil, "Nothing is claimed about a speaker it can't measure")

        opening.knock(on: "speakers")
        #expect(sound.knocks.last == [:], "The last knock lands together")
        play(opening, 3)
        #expect(opening.step == .together)
        #expect(opening.traveller.id == "airpods")
        play(opening, 3)
        #expect(hasEnded && sound.hasEnded)
    }

    @Test func oneSpeakerNeedsOneKnock() {
        let sound = QuietSound()
        let opening = Opening(outputs: [speakers], sound: sound)
        arrive(opening)
        opening.knock(on: "speakers")
        play(opening, 5)
        #expect(opening.step == .over)
        #expect(sound.knocks.count == 2, "It lands, and you knock")
    }

    @Test func withNothingToMeasureItSkipsStraightToTheLastKnock() {
        let sound = QuietSound()
        sound.canListen = false
        let opening = Opening(outputs: [speakers, airPods], sound: sound)
        arrive(opening)
        opening.knock(on: "speakers")
        play(opening, 6)
        opening.knock(on: "speakers")
        play(opening, 3)
        #expect(opening.step == .linedUp)
    }

    @Test func theCastIsRealSpeakersWithTheMacsFirst() {
        let model = PreviewData.model(ticks: ["klipsch", "airpods"], kodamaOutputStatus: .installed)
        #expect(Opening.cast(from: model.devices).first == speakers)
        model.rooms.hide(speakers)
        #expect(model.devices.defaultOutput == PreviewData.kodamaOutput)
        #expect(Opening.cast(from: model.devices) == model.devices.listedOutputs)
    }

    @Test func aRoomItCannotHearStillReachesTheEnd() async {
        let sound = QuietSound()
        sound.arrivals = [:]
        let opening = Opening(outputs: [speakers, klipsch], sound: sound)
        arrive(opening)
        opening.knock(on: "speakers")
        play(opening, 6)
        opening.knock(on: "speakers")
        play(opening, 3)
        opening.lineUp()
        while opening.step == .listening {
            await Task.yield()
        }
        #expect(opening.lateness.isEmpty)
        opening.knock(on: "speakers")
        play(opening, 6)
        #expect(opening.step == .over)
    }

    @Test func leavingEndsItOnce() {
        let sound = QuietSound()
        let opening = Opening(outputs: [speakers, klipsch], sound: sound)
        var ends = 0
        opening.ended = { ends += 1 }
        arrive(opening)
        opening.stop()
        opening.stop()
        play(opening, 2)
        #expect(ends == 1 && sound.hasEnded)
    }

    @Test func clickingItWhileItPeeksMakesItFall() {
        let sound = QuietSound()
        let opening = Opening(outputs: [speakers, klipsch], sound: sound)
        opening.begin(ceiling: 12.7, brim: 0.5)
        play(opening, 1.2)
        #expect(opening.step == .peeking)
        opening.knock(on: "speakers")
        play(opening, 1)
        #expect(opening.step == .landed)
        #expect(opening.actors[0].roll == 0, "It lands on its feet")
        #expect(sound.knocks.count == 1)
        play(opening, 4)
        #expect(opening.step == .alone && opening.arrival == 1)
    }

    /// Up to where it waits for the first knock.
    private func arrive(_ opening: Opening) {
        opening.begin(ceiling: 12.7, brim: 0.5)
        play(opening, 6.5)
    }

    private func play(_ opening: Opening, _ seconds: Double) {
        for _ in 0..<Int(seconds * 60) {
            opening.advance(by: 1 / 60)
        }
    }
}
