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

    @Test func itKeepsCountingASongTheSameWay() throws {
        var tracker = BeatTracker(sampleRate: Self.sampleRate)
        let song = drums(period: 60 / 174, seconds: 24)
        let pieces = stride(from: 0, to: 24.0, by: 1).map { Array(song[Int($0 * Self.sampleRate)..<Int(($0 + 1) * Self.sampleRate)]) }
        var counts: [Double] = []
        for (second, piece) in pieces.enumerated() {
            tracker.hear(piece, at: Double(second))
            counts += tracker.beat.map { [$0.period] } ?? []
        }
        #expect(counts.count > 15 && counts.max()! - counts.min()! < 0.01)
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

    /// The same noise every time, -1 to 1.
    private struct Dice {
        private var state: UInt64 = 42

        mutating func roll() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(Int64(bitPattern: state) >> 32) / Double(Int32.max)
        }
    }
}
