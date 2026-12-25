import Foundation
import KodamaCore
import Testing

struct BeatTrackerTests {
    private static let sampleRate = 44_100.0

    @Test(arguments: [84.0, 100, 120, 128, 150]) func itFindsTheBeatOfADrumLoop(beatsPerMinute: Double) throws {
        let period = 60 / beatsPerMinute
        var tracker = BeatTracker(sampleRate: Self.sampleRate)
        play(drums(period: period, seconds: 8), to: &tracker, from: 1000)
        let beat = try #require(tracker.beat)
        #expect(abs(beat.period - period) < 0.012 * period)
        // The first beat falls half a period in.
        let off = remainder(beat.time - 1000 - period / 2, period)
        #expect(abs(off) < 0.03, "\(off) s off")
    }

    @Test(arguments: [(120.0, 100.0), (120, 160), (120, 170), (92, 128), (92, 138), (128, 84)])
    func itFollowsASongThatChanges(from first: Double, to second: Double) throws {
        var tracker = BeatTracker(sampleRate: Self.sampleRate)
        play(drums(period: 60 / first, seconds: 8), to: &tracker, from: 0)
        play(drums(period: 60 / second, seconds: 10), to: &tracker, from: 8)
        let period = try #require(tracker.beat).period
        // Half as fast is on the beat too.
        #expect(abs(remainder(log2(period * second / 60), 1)) < 0.02, "\(60 / period) a minute")
    }

    /// Kicks off the beat, which sound a little like other tempos, and twice or half as fast.
    @Test(arguments: [70.0, 142]) func itKeepsCountingASongTheSameWay(beatsPerMinute: Double) {
        var tracker = BeatTracker(sampleRate: Self.sampleRate)
        let song = funk(beatsPerMinute: beatsPerMinute, seconds: 30)
        var counts: [Double] = []
        for second in 0..<30 {
            tracker.hear(Array(song[second * Int(Self.sampleRate)..<(second + 1) * Int(Self.sampleRate)]), at: Double(second))
            counts += tracker.beat.map { [$0.period] } ?? []
        }
        #expect(counts.count > 20)
        #expect(zip(counts, counts.dropFirst()).allSatisfy { abs($0 / $1 - 1) < 0.05 }, "\(counts.map { Int(60 / $0) })")
    }

    @Test func aFastHardSongHasMoreEnergyThanASlowSoftOne() throws {
        func energy(period: Double, chord: Float) throws -> Double {
            var tracker = BeatTracker(sampleRate: Self.sampleRate)
            let held = (0..<Int(8 * Self.sampleRate)).map { chord * sinf(Float($0) * 2 * .pi * 220 / Float(Self.sampleRate)) }
            play(zip(drums(period: period, seconds: 8), held).map(+), to: &tracker, from: 0)
            return try #require(tracker.beat).energy
        }
        let (fast, slow) = try (energy(period: 0.43, chord: 0), energy(period: 0.8, chord: 0.3))
        #expect(fast > slow + 0.3, "\(fast) and \(slow)")
    }

    @Test func noiseSilenceAndAHeldNoteHaveNoBeat() {
        var dice = Dice()
        let noise = (0..<Int(8 * Self.sampleRate)).map { _ in Float(0.3 * dice.roll()) }
        let note = (0..<Int(8 * Self.sampleRate)).map { 0.3 * sinf(Float($0) * 2 * .pi * 220 / Float(Self.sampleRate)) }
        for sound in [noise, note, [Float](repeating: 0, count: noise.count)] {
            var tracker = BeatTracker(sampleRate: Self.sampleRate)
            play(sound, to: &tracker, from: 0)
            #expect(tracker.beat == nil)
        }
    }

    @Test func aGapStartsOver() {
        var tracker = BeatTracker(sampleRate: Self.sampleRate)
        play(drums(period: 0.5, seconds: 8), to: &tracker, from: 0)
        #expect(tracker.beat != nil)
        tracker.hear([Float](repeating: 0, count: 4410), at: 20)
        #expect(tracker.beat == nil)
    }

    private func play(_ sound: [Float], to tracker: inout BeatTracker, from start: Double) {
        let piece = Int(0.97 * Self.sampleRate)
        for index in stride(from: 0, to: sound.count, by: piece) {
            tracker.hear(Array(sound[index..<min(index + piece, sound.count)]), at: start + Double(index) / Self.sampleRate)
        }
    }

    /// A kick on each beat, a snare on every other and a hat in between, over a chord.
    private func drums(period: Double, seconds: Double) -> [Float] {
        var dice = Dice()
        return (0..<Int(seconds * Self.sampleRate)).map { frame in
            let time = Double(frame) / Self.sampleRate - period / 2
            let chord = 0.05 * (sin(time * 2 * .pi * 220) + sin(time * 2 * .pi * 277) + sin(time * 2 * .pi * 330))
            guard time >= 0 else {
                return Float(chord)
            }
            let since = time.truncatingRemainder(dividingBy: period)
            let isBackbeat = Int(time / period) % 2 == 1
            let kick = 0.6 * exp(-since * 18) * sin(2 * .pi * 60 * since)
            let snare = isBackbeat ? 0.25 * exp(-since * 25) * dice.roll() : 0
            let sinceHat = (time + period / 2).truncatingRemainder(dividingBy: period)
            let hat = 0.08 * exp(-sinceHat * 60) * dice.roll()
            return Float(chord + kick + snare + hat)
        }
    }

    /// Sixteen steps to a bar: kicks on and off the beat, a snare on 4 and 12, and a hat on
    /// every other step, none played quite the same twice.
    private func funk(beatsPerMinute: Double, seconds: Double) -> [Float] {
        var dice = Dice()
        var song = [Float](repeating: 0, count: Int(seconds * Self.sampleRate))
        let step = 15 / beatsPerMinute
        for index in 0..<Int(seconds / step) {
            let start = Int(max(Double(index) * step + 0.008 * dice.roll(), 0) * Self.sampleRate)
            let loudness = 1 + 0.16 * dice.roll()
            for frame in start..<min(start + Int(0.25 * Self.sampleRate), song.count) {
                let since = Double(frame - start) / Self.sampleRate
                let kick = [0, 3, 6, 10].contains(index % 16) ? 0.6 * exp(-since * 18) * sin(2 * .pi * 60 * since) : 0
                let snare = [4, 12].contains(index % 16) ? 0.25 * exp(-since * 25) * dice.roll() : 0
                let hat = index % 2 == 0 ? 0.08 * exp(-since * 60) * dice.roll() : 0
                song[frame] += Float(loudness * (kick + snare + hat))
            }
        }
        return song
    }

    /// The same noise every time, -1 to 1.
    private struct Dice {
        private var state: UInt64 = 42

        mutating func roll() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(Int64(bitPattern: state) >> 32) / Double(Int32.max)
        }
    }
}
