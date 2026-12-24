import KodamaCore
import Testing

struct SyncFollowerTests {
    private typealias Follower = SyncFollower<String>

    private let curve = SettlingCurve([.init(time: 7, latency: 0.182), .init(time: 60, latency: 0.225), .init(time: 86, latency: 0.24)])!

    /// A listen that heard speakers at `latencies`.
    private func points(_ latencies: [String: Double], at time: Double) -> [String: SettlingCurve.Point] {
        latencies.mapValues { .init(time: time, latency: $0) }
    }

    @Test func aWiredSpeakerMisheardOnceIsHeardAgain() {
        var follower = Follower(wireless: ["bluetooth"], wired: ["mac"])
        #expect(follower.heard(points(["mac": 0.212, "bluetooth": 0.27], at: 5), delays: [:], at: 5) == .wait)
        #expect(follower.unknown == ["mac", "bluetooth"])
        #expect(follower.heard(points(["mac": 0.27, "bluetooth": 0.27], at: 15), delays: [:], at: 15) != .wait)
        #expect(follower.unknown == ["mac", "bluetooth"])
        _ = follower.heard(points(["mac": 0.271, "bluetooth": 0.27], at: 25), delays: [:], at: 25)
        #expect(follower.unknown == ["bluetooth"], "Twice in the same place is certain")
        #expect(follower.heard(points(["bluetooth": 0.27], at: 45), delays: [:], at: 45) != .wait, "It still counts without listening to it")
        follower.disturb()
        #expect(follower.unknown == ["mac", "bluetooth"])
    }

    @Test func wiredSpeakersAreLeftAloneOnceHeardInStep() {
        var follower = Follower(wireless: [], wired: ["mac", "usb"])
        var usb = 0.22
        for time in [5.0, 14] {
            #expect(follower.unknown == ["mac", "usb"])
            let step = follower.heard(points(["mac": 0.27, "usb": 0.22], at: time), delays: ["usb": usb - 0.22], at: time)
            if case .move(let corrections, _) = step {
                usb += corrections["usb", default: 0]
            }
        }
        #expect(abs(usb - 0.27) < 1e-9)
        #expect(follower.unknown == ["mac", "usb"], "They still have to be heard landing together")
        #expect(follower.heard(points(["mac": 0.27, "usb": 0.22], at: 29), delays: ["usb": 0.05], at: 29) != .wait)
        #expect(follower.unknown.isEmpty)
        follower.disturb()
        #expect(follower.unknown == ["mac", "usb"])
    }

    @Test func movesSpeakersOnTopOfTheDelaysTheyHave() {
        var follower = Follower(wireless: ["bluetooth"], wired: ["mac"])
        let step = follower.heard(points(["mac": 0.25, "bluetooth": 0.27], at: 5), delays: ["mac": 0.01], at: 5)
        guard case .move(let corrections, isUnlikeLastTime: false) = step else {
            Issue.record("They're 10 ms apart")
            return
        }
        #expect(abs(corrections["mac", default: 0] - 0.01) < 1e-9)
        #expect(corrections["bluetooth"] == 0)
    }

    @Test func aStartUnlikeTheLastGoesOnFromWhereTheSpeakersAre() throws {
        var follower = Follower(wireless: ["bluetooth"], wired: ["mac"], curves: ["bluetooth": curve])
        let lead = try #require(follower.leads(at: 7)["bluetooth"])
        let off = points(["mac": 0.3, "bluetooth": 0.2], at: 7)
        #expect(follower.heard(off, delays: ["bluetooth": lead], at: 7) == .wait)
        guard case .move(_, isUnlikeLastTime: true) = follower.heard(off, delays: ["bluetooth": lead], at: 7) else {
            Issue.record("Two that agree are believed")
            return
        }
        #expect(follower.leads(at: 8).isEmpty)
    }

    @Test func onlyAStartItHeardTellsHowASpeakerSettles() throws {
        func settling(isFromStart: Bool = true, from start: Double, curves: [String: SettlingCurve] = [:]) -> [String: SettlingCurve]? {
            var follower = Follower(wireless: ["bluetooth"], wired: ["mac"], curves: curves, isFromStart: isFromStart)
            var step = Follower.Step.wait
            for time in [start, start + 16] {
                step = follower.heard(points(["mac": 0.24, "bluetooth": 0.24], at: time), delays: [:], at: time)
            }
            guard case .keep(let settling) = step else {
                return nil
            }
            return settling
        }
        #expect(settling(from: 8)?.keys.map { $0 } == ["bluetooth"])
        #expect(settling(from: 600) == [:], "Music that started late")
        #expect(settling(isFromStart: false, from: 8) == [:], "After a dropout or Align")
        let late = try #require(settling(from: 600, curves: ["bluetooth": curve])?["bluetooth"])
        #expect(abs(late.settled - late.latency(at: 7) - 0.058) < 1e-9, "What it knew stays")
    }

    @Test func givesUpOnASpeakerItNeverHears() {
        var follower = Follower(wireless: ["headphones"], wired: ["mac"])
        for _ in 0..<3 {
            #expect(!follower.isOutOfEarshot)
            #expect(follower.status(isAligned: false, canListen: true) == .syncing)
            _ = follower.heard(points(["mac": 0.27], at: 5), delays: [:], at: 5)
        }
        #expect(follower.isOutOfEarshot)
        #expect(follower.status(isAligned: false, canListen: true) == .unaligned)
        follower.disturb()
        #expect(!follower.isOutOfEarshot)

        var quiet = Follower(wireless: ["bluetooth"], wired: ["mac"])
        for _ in 0..<5 {
            _ = quiet.heard(nil, delays: [:], at: 5)
        }
        #expect(!quiet.isOutOfEarshot, "Quiet music says nothing about the speakers")
        #expect(quiet.wait > .seconds(10))

        var known = Follower(wireless: ["bluetooth"], wired: ["mac"])
        _ = known.heard(points(["mac": 0.27, "bluetooth": 0.27], at: 5), delays: [:], at: 5)
        for _ in 0..<5 {
            _ = known.heard(points(["mac": 0.27], at: 20), delays: [:], at: 20)
        }
        #expect(!known.isOutOfEarshot, "It was heard before")
    }

    @Test func inStepOnlyOnceHeardAndNotAfterADropout() {
        var follower = Follower(wireless: ["bluetooth"], wired: ["mac"])
        #expect(follower.status(isAligned: true, canListen: true) == .syncing)
        #expect(follower.status(isAligned: true, canListen: false) == .aligned)
        #expect(follower.status(isAligned: false, canListen: false) == .unaligned)
        let together = points(["mac": 0.27, "bluetooth": 0.27], at: 5)
        _ = follower.heard(together, delays: [:], at: 5)
        #expect(follower.status(isAligned: true, canListen: false) == .inStep)

        follower.disturb()
        #expect(follower.status(isAligned: true, canListen: false) == .unaligned, "It may not be where it was")
        for _ in 0..<3 {
            _ = follower.heard([:], delays: [:], at: 40)
        }
        #expect(follower.status(isAligned: true, canListen: true) == .unaligned)
        _ = follower.heard(together, delays: [:], at: 60)
        #expect(follower.status(isAligned: true, canListen: true) == .inStep)
    }
}
