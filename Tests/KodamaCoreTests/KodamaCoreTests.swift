import Foundation
import Testing
@testable import KodamaCore

struct ArrivalDetectorTests {
    /// Deterministic noise so a failing run can be reproduced.
    private struct SeededNoise {
        var state: UInt64

        mutating func next(amplitude: Float) -> Float {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return amplitude * (Float(state >> 40) / Float(1 << 24) * 2 - 1)
        }
    }

    private func recording(
        chirp: [Float], at offset: Int, length: Int, gain: Float, noise amplitude: Float
    ) -> [Float] {
        var noise = SeededNoise(state: 42)
        var samples = (0..<length).map { _ in noise.next(amplitude: amplitude) }
        for (index, sample) in chirp.enumerated() where offset + index < length {
            samples[offset + index] += gain * sample
            // A weaker reflection 7 ms later, like a nearby wall.
            let echo = offset + index + 336
            if echo < length {
                samples[echo] += 0.4 * gain * sample
            }
        }
        return samples
    }

    @Test func findsChirpBuriedInNoise() throws {
        let chirp = Chirp.sweep(sampleRate: 48_000)
        let samples = recording(chirp: chirp, at: 9_617, length: 72_000, gain: 0.05, noise: 0.05)

        let arrival = try #require(ArrivalDetector.locate(chirp, in: samples))

        #expect(arrival.frame == 9_617)
        #expect(arrival.strength > ArrivalDetector.minimumStrength)
    }

    @Test func findsChirpAtStartOfRecording() throws {
        let chirp = Chirp.sweep(sampleRate: 44_100)
        let samples = recording(chirp: chirp, at: 0, length: 30_000, gain: 0.5, noise: 0.01)

        let arrival = try #require(ArrivalDetector.locate(chirp, in: samples))

        #expect(arrival.frame == 0)
    }

    @Test func reportsWeakStrengthForPureNoise() throws {
        let chirp = Chirp.sweep(sampleRate: 48_000)
        var noise = SeededNoise(state: 7)
        let samples = (0..<60_000).map { _ in noise.next(amplitude: 0.1) }

        let arrival = try #require(ArrivalDetector.locate(chirp, in: samples))

        #expect(arrival.strength < ArrivalDetector.minimumStrength)
    }

    @Test func rejectsRecordingShorterThanReference() {
        let chirp = Chirp.sweep(sampleRate: 48_000)

        #expect(ArrivalDetector.locate(chirp, in: Array(chirp.prefix(100))) == nil)
    }
}

struct ChirpTests {
    @Test func hasRequestedLengthAndStaysInRange() {
        let chirp = Chirp.sweep(sampleRate: 48_000)

        #expect(chirp.count == 19_200)
        #expect(chirp.allSatisfy { abs($0) <= Chirp.amplitude })
        #expect(abs(chirp[0]) < 0.001)
    }
}

struct AlignmentPlanTests {
    @Test func delaysFasterOutputsToMatchSlowest() {
        let delays = AlignmentPlan.delays(latencies: ["speakers": 0.010, "klipsch": 0.210, "jbl": 0.160])

        #expect(abs(delays["speakers", default: -1] - 0.200) < 1e-9)
        #expect(delays["klipsch"] == 0)
        #expect(abs(delays["jbl", default: -1] - 0.050) < 1e-9)
    }

    @Test func aNegativeCorrectionShiftsEveryoneLater() {
        let delays = AlignmentPlan.delays(
            latencies: ["speakers": 0.010, "klipsch": 0.210],
            corrections: ["klipsch": -0.005, "unplugged": 1.0]
        )

        #expect(delays["klipsch"] == 0)
        #expect(abs(delays["speakers", default: -1] - 0.205) < 1e-9)
        #expect(delays["unplugged"] == nil)
    }

    @Test func emptyPlanIsEmpty() {
        #expect(AlignmentPlan.delays(latencies: [String: Double]()).isEmpty)
    }

    @Test func combineTakesMedian() {
        #expect(AlignmentPlan.combine([0.2, 0.9, 0.21]) == 0.21)
        #expect(AlignmentPlan.combine([0.2, 0.4]) == 0.30000000000000004)
        #expect(AlignmentPlan.combine([]) == nil)
        #expect(AlignmentPlan.spread([0.2, 0.9, 0.21]) == 0.7)
    }
}

struct DelayLineTests {
    @Test func readsBackWithDelayAndWrapsAround() {
        let line = DelayLine(capacity: 4)
        let first: [Float] = [1, -1, 2, -2, 3, -3]
        line.write(first, frameCount: 3, sourceChannels: 2)

        #expect(line.sample(channel: 0, framesAgo: 1) == 3)
        #expect(line.sample(channel: 1, framesAgo: 3) == -1)
        #expect(line.sample(channel: 0, framesAgo: 4) == 0)

        let mono: [Float] = [4, 5]
        line.write(mono, frameCount: 2, sourceChannels: 1)

        #expect(line.sample(channel: 1, framesAgo: 1) == 5)
        #expect(line.sample(channel: 0, framesAgo: 4) == 2)
        #expect(line.sample(channel: 0, framesAgo: 5) == 0)
    }
}

struct SoftClipTests {
    @Test func leavesNormalLevelsAlone() {
        #expect(SoftClip.apply(0.5) == 0.5)
        #expect(SoftClip.apply(-0.9) == -0.9)
    }

    @Test func neverExceedsFullScaleAndStaysSmooth() {
        let loud = SoftClip.apply(1.8)
        #expect(loud <= 1 && loud > 0.98)
        #expect(SoftClip.apply(-1.8) == -loud)
        #expect(SoftClip.apply(0.95) > SoftClip.apply(0.92))
    }
}

struct MusicAlignerTests {
    /// Noise with a little memory, closer to music than white noise is.
    private func music(count: Int, seed: UInt64) -> [Float] {
        var state = seed
        var last: Float = 0
        return (0..<count).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let white = Float(state >> 40) / Float(1 << 24) * 2 - 1
            last = 0.85 * last + 0.15 * white
            return last
        }
    }

    private static let rate = 48_000.0

    /// Three seconds from the middle of some music, and what a microphone hears around then
    /// from a speaker that's `latency` late and `creep` later every second, with a louder
    /// reflection behind it and a noisy room around it.
    private func listen(latency: Double, creep: Double = 0, noise: Float) -> (reference: [Float], recording: [Float]) {
        let program = music(count: Int(6 * Self.rate), seed: 3)
        let room = music(count: Int(4.5 * Self.rate), seed: 11)
        let start = 1.0
        let recording = room.indices.map { index in
            let elapsed = Double(index) / Self.rate - MusicAligner.margin
            func played(_ delay: Double) -> Float {
                let position = (start + elapsed - delay - creep * elapsed) * Self.rate
                let fraction = Float(position - position.rounded(.down))
                return program[Int(position)] * (1 - fraction) + program[Int(position) + 1] * fraction
            }
            return 0.6 * played(latency) + 0.8 * played(latency + 0.0137) + noise * room[index]
        }
        return (Array(program[Int(start * Self.rate)..<Int((start + 3) * Self.rate)]), recording)
    }

    @Test(arguments: [(0.012, 0, 0.5), (0.242, 0, 2), (0.200, 0.000_75, 0.5), (0.480, -0.000_5, 0.5)] as [(Double, Double, Float)])
    func hearsWhenASpeakersMusicArrives(latency: Double, creep: Double, noise: Float) throws {
        let (reference, recording) = listen(latency: latency, creep: creep, noise: noise)
        let arrival = try #require(MusicAligner.arrival(of: reference, in: recording, sampleRate: Self.rate))
        #expect(abs(arrival - latency - 1.5 * creep) < 0.002)
    }

    /// The same speaker is heard straight, off a wall and from its other half. Going back and
    /// forth between those would look like it's moving.
    @Test(arguments: [0.242, 0.242 + 0.0137])
    func staysWithTheArrivalItWasFollowing(followed: Double) throws {
        let (reference, recording) = listen(latency: 0.242, noise: 0.5)
        let window = (followed - 0.03)...(followed + 0.03)
        let arrival = try #require(MusicAligner.arrival(of: reference, in: recording, sampleRate: Self.rate, within: window))
        #expect(abs(arrival - followed) < 0.002)
    }

    @Test func hearsNothingInARoomWithoutTheMusic() {
        let (reference, recording) = listen(latency: 0.2, noise: 0)
        let room = music(count: recording.count, seed: 11)
        #expect(MusicAligner.arrival(of: reference, in: room, sampleRate: Self.rate) == nil)
        #expect(MusicAligner.arrival(of: reference, in: recording, sampleRate: Self.rate, within: 0.3...0.38) == nil)
        #expect(MusicAligner.arrival(of: reference, in: [Float](repeating: 0, count: Int(3.6 * Self.rate)), sampleRate: Self.rate) == nil)
    }

    @Test func resamplesToTheRequestedLength() {
        let samples = [Float](repeating: 1, count: 44_100)
        #expect(abs(MusicAligner.resample(samples, from: 44_100, to: 48_000).count - 48_000) <= 2)
    }
}

struct SyncTrackerTests {
    /// Plays `latencies`, each a speaker's delay some seconds after it started, for `minutes`
    /// with a tracker moving them, and says how far apart they were heard at every listen.
    private func follow(for minutes: Double, _ latencies: [String: (Double) -> Double]) -> (tracker: SyncTracker<String>, listens: [(time: Double, spread: Double)]) {
        var tracker = SyncTracker<String>()
        var delays: [String: Double] = [:]
        var listens: [(Double, Double)] = []
        // Fading the others out, listening and working it out take a while too.
        let listening = 5.0
        var time = Double(tracker.wait.components.seconds) + listening
        while time < minutes * 60 {
            let arrivals = Dictionary(uniqueKeysWithValues: latencies.map { ($0.key, $0.value(time) + delays[$0.key, default: 0]) })
            listens.append((time, arrivals.values.max()! - arrivals.values.min()!))
            if case .move(let corrections) = tracker.heard(arrivals) {
                delays.merge(corrections) { $0 + $1 }
            }
            time += Double(tracker.wait.components.seconds) + listening
        }
        return (tracker, listens)
    }

    @Test func followsASpeakerUntilItSettles() {
        // Measured on a Bluetooth speaker: 190 ms at first, 0.73 ms more every second, then 247 ms.
        let (tracker, listens) = follow(for: 30, ["mac": { _ in 0.2706 }, "bluetooth": { min(0.19 + 0.00073 * $0, 0.247) }])
        #expect(tracker.isInStep)
        #expect(listens.dropFirst(2).allSatisfy { $0.spread < 0.02 })
        #expect(listens.filter { $0.time > 120 }.allSatisfy { $0.spread < SyncCheck.unheard })
        #expect(listens.count < 18, "It leaves speakers in step alone")
    }

    @Test func followsASpeakerThatStartsInStepButIsStillSettling() {
        let (tracker, listens) = follow(for: 5, ["mac": { _ in 0.2 }, "bluetooth": { min(0.195 + 0.00073 * $0, 0.24) }])
        #expect(tracker.isInStep)
        #expect(listens.allSatisfy { $0.spread < 0.025 })
    }

    @Test func linesUpSpeakersOfEveryKindOnce() {
        let (tracker, listens) = follow(for: 10, ["usb": { _ in 0.012 }, "bluetooth": { _ in 0.18 }, "airplay": { _ in 0.21 }])
        #expect(tracker.isInStep)
        #expect(listens.dropFirst(2).allSatisfy { $0.spread < 1e-9 })
    }

    @Test func aWildListenNeverMovesASettlingSpeaker() {
        // What two listens in a row came back with on a real pair, the first one wrong.
        var tracker = SyncTracker<String>()
        #expect(tracker.heard(["mac": 0.2706, "bluetooth": 0.0058]) == .wait)
        #expect(tracker.heard(["mac": 0.2706, "bluetooth": 0.2121]) == .wait)
        guard case .move(let corrections) = tracker.heard(["mac": 0.2706, "bluetooth": 0.2198]) else {
            Issue.record("Two that agree are believed")
            return
        }
        #expect(abs(corrections["bluetooth", default: 0] - 0.0508) < 1e-9)
    }

    @Test func oneOddListenMovesNothingButTwoAlikeDo() {
        var tracker = SyncTracker<String>()
        #expect(tracker.heard(["a": 0.27, "b": 0.27]) == .keep)
        #expect(tracker.heard(["a": 0.27, "b": 0.255]) == .wait)
        #expect(tracker.heard(["a": 0.27, "b": 0.27]) == .keep)
        #expect(tracker.heard(["a": 0.27, "b": 0.255]) == .wait)
        #expect(tracker.wait == .seconds(4))
        #expect(tracker.isInStep)
        guard case .move(let corrections) = tracker.heard(["a": 0.27, "b": 0.256]) else {
            Issue.record("The second listen like it is believed")
            return
        }
        #expect(abs(corrections["b", default: 0] - 0.014) < 1e-9)
        #expect(!tracker.isInStep)

        #expect(tracker.heard(["a": 0.27, "b": 0.27]) == .keep)
        #expect(tracker.heard(["a": 0.27, "b": 0.262]) == .wait)
        #expect(tracker.heard(["a": 0.262, "b": 0.27]) == .wait, "Two that contradict each other aren't")
    }

    @Test func givesUpOnSpeakersItCannotHearButKeepsTrying() {
        var tracker = SyncTracker<String>()
        for _ in 0..<3 {
            #expect(tracker.heard(nil) == .wait)
            #expect(tracker.wait == .seconds(10), "They may still be settling")
        }
        #expect(tracker.isLost)
        #expect(tracker.heard(["a": 0.2, "b": 0.6]) == .wait, "Too far apart to believe")
        #expect(tracker.wait == .seconds(20))
        #expect(tracker.heard(["a": 0.27, "b": 0.27]) == .keep)
        #expect(!tracker.isLost)
        tracker.disturb()
        #expect(!tracker.isInStep)
        #expect(tracker.wait == .seconds(4))
    }
}

struct ConsensusTests {
    @Test func ignoresARunThatLandedElsewhere() throws {
        let result = try #require(AlignmentPlan.consensus([0.360, 0.459, 0.3605, 0.361, 0.3601], tolerance: 0.003, minimumAgreeing: 3))
        #expect(abs(result.value - 0.3603) < 0.0005)
        #expect(result.spread < 0.002)
    }

    @Test func refusesWhenRunsDisagree() {
        #expect(AlignmentPlan.consensus([0.36, 0.46, 0.41, 0.39, 0.50], tolerance: 0.003, minimumAgreeing: 3) == nil)
        #expect(AlignmentPlan.consensus([0.36, 0.3601], tolerance: 0.003, minimumAgreeing: 3) == nil)
    }

    @Test func aSpeakerStillSettlingCountsWhereItHasGotTo() throws {
        // Beeps on a Bluetooth speaker a minute after it started.
        let creeping = [(1.6, 0.23735), (4.9, 0.23910), (8.2, 0.24158), (11.5, 0.24240), (14.8, 0.24454)]
        let result = try #require(AlignmentPlan.latest(ofCreeping: creeping, tolerance: 0.003, minimumAgreeing: 3))
        #expect(abs(result.value - 0.2445) < 0.001)
        let scattered = [(1.6, 0.36), (4.9, 0.46), (8.2, 0.41), (11.5, 0.39), (14.8, 0.50)]
        #expect(AlignmentPlan.latest(ofCreeping: scattered, tolerance: 0.003, minimumAgreeing: 3) == nil)
        #expect(AlignmentPlan.latest(ofCreeping: [(0, 0.05), (3, 0.41), (6, 0.18)], tolerance: 0.003, minimumAgreeing: 2) == nil, "A line goes through any two")
        #expect(AlignmentPlan.latest(ofCreeping: [(0, 0.2), (3, 0.3), (6, 0.4)], tolerance: 0.003, minimumAgreeing: 3) == nil, "No speaker creeps that fast")
    }
}

struct DropoutLogTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func oneGlitchIsNoWarning() {
        var log = DropoutLog<String>()
        log.record("kitchen", at: start)
        #expect(log.cuttingOut(at: start).isEmpty)
    }

    @Test func repeatedDropoutsWarn() {
        var log = DropoutLog<String>()
        for minute in [0.0, 2, 4] {
            log.record("kitchen", at: start.addingTimeInterval(minute * 60))
        }
        #expect(log.cuttingOut(at: start.addingTimeInterval(5 * 60)) == ["kitchen"])
    }

    @Test func aBurstCountsOnce() {
        var log = DropoutLog<String>()
        for second in [0.0, 1, 2, 3] {
            log.record("kitchen", at: start.addingTimeInterval(second))
        }
        #expect(log.count(for: "kitchen", at: start.addingTimeInterval(10)) == 1)
    }

    @Test func oldDropoutsAreForgotten() {
        var log = DropoutLog<String>()
        for minute in [0.0, 1, 2] {
            log.record("kitchen", at: start.addingTimeInterval(minute * 60))
        }
        #expect(log.cuttingOut(at: start.addingTimeInterval(3 * 60)) == ["kitchen"])
        #expect(log.cuttingOut(at: start.addingTimeInterval(13 * 60)).isEmpty)
        #expect(log.count(for: "kitchen", at: start.addingTimeInterval(13 * 60)) == 0)
    }
}

@Suite struct KnockTests {
    @Test func smallerBlocksRingHigherAndEveryKnockDiesAway() {
        let small = Knock.samples(pitch: 1_000, sampleRate: 48_000)
        let big = Knock.samples(pitch: 400, sampleRate: 48_000)
        #expect(crossings(small) > crossings(big))
        for knock in [small, big] {
            #expect(knock.allSatisfy { abs($0) <= 0.5 })
            #expect(knock.suffix(480).allSatisfy { abs($0) < 0.01 })
        }
    }

    private func crossings(_ samples: [Float]) -> Int {
        zip(samples.prefix(4_800), samples.dropFirst()).count { ($0 < 0) != ($1 < 0) }
    }
}
