import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct VisitsTests {
    @Test func onlyASpeakerThatWasReallyGoneIsGreeted() {
        let start = ContinuousClock.now
        var returns = Returns(here: ["speakers", "klipsch"])
        #expect(returns.follow(["speakers", "klipsch", "airpods"], at: start) == ["airpods"], "It was never here before")
        #expect(returns.follow(["speakers"], at: start + .seconds(5)).isEmpty)
        #expect(returns.follow(["speakers", "klipsch"], at: start + .seconds(20)).isEmpty, "Its link only blinked")
        #expect(returns.follow(["speakers", "klipsch", "airpods"], at: start + .seconds(70)) == ["airpods"])
    }

    @Test func whatReconnectsAsTheMacWakesIsNoNews() {
        let start = ContinuousClock.now
        var returns = Returns(here: ["speakers"])
        returns.wake(at: start)
        #expect(returns.follow(["speakers", "klipsch"], at: start + .seconds(4)).isEmpty)
        #expect(returns.follow(["speakers", "klipsch", "airpods"], at: start + .seconds(60)) == ["airpods"])
    }

    @Test(arguments: SpiritShape.allCases) func aSpiritDropsOntoItsNameAndLeavesForTheMenuBar(shape: SpiritShape) {
        let peek = Peek(id: "klipsch", name: "Klipsch", shape: shape, menuBarHeight: 37, isStill: false)
        play(peek, 1.2)
        #expect(peek.step == .peeking)
        #expect((peek.ceiling - peek.spirit.height - shape.crownToEyes) * peek.unit > 37 + shape.eyeRadius * peek.unit, "Its eyes are out from under the menu bar")
        play(peek, 1.6)
        #expect(peek.step == .standing)
        #expect(peek.spirit.height == 0 && peek.spirit.roll == 0)
        #expect(peek.tag.value > 0.95, "Its name can be read")
        play(peek, 2.4)
        #expect(peek.step == .over && peek.flight == 1)
    }

    @Test func withReducedMotionItOnlyFades() {
        let peek = Peek(id: "klipsch", name: "Klipsch", shape: .tower, menuBarHeight: 37, isStill: true)
        play(peek, 1)
        #expect(peek.spirit.height == 0 && peek.tag.value > 0.95)
        play(peek, 2.5)
        #expect(peek.step == .over && peek.flight == nil && peek.tag.value < 0.05)
    }

    @Test func turningTheVolumeIsNoticedOnceAndKodamasOwnChangesArent() {
        let speakers = PreviewData.speakers
        var settings = KodamaSettings()
        settings.ticks = [speakers.uid]
        let model = KodamaModel(previewOutputs: [speakers], apps: [], settings: settings, defaultOutputID: speakers.id)
        var turns = 0
        model.rooms.volumeTurned = { turns += 1 }
        model.devices.note(volume: 0.5, muted: false, of: speakers.id)
        model.rooms.rememberBalance()
        model.rooms.followOutputLevel()
        #expect(turns == 0)
        model.devices.note(volume: 0.6, muted: false, of: speakers.id)
        model.rooms.followOutputLevel()
        model.rooms.followOutputLevel()
        #expect(turns == 1)
        #expect(model.rooms.levels.map(\.volume).map { ($0 * 10).rounded() } == [6])
        model.devices.note(volume: nil, muted: true, of: speakers.id)
        model.rooms.followOutputLevel()
        #expect(turns == 2 && model.rooms.levels.map(\.isMuted) == [true])
        model.rooms.setVolume(0.2, for: speakers)
        model.rooms.followOutputLevel()
        #expect(turns == 2, "Its own slider needs no answer")
    }

    @Test(arguments: [false, true]) func awakeSpiritsHangInUntilTheVolumeHasBeenStill(isStill: Bool) throws {
        let cast = [PreviewData.speakers, PreviewData.klipsch, PreviewData.airPods, PreviewData.display]
        func levels(_ volume: Double) -> [Chorus.Level] {
            cast.map { Chorus.Level(speaker: $0, volume: volume, isMuted: false) }
        }
        let chorus = Chorus(levels(0.5), menuBarHeight: 37, isStill: isStill)
        play(chorus, 1)
        #expect(chorus.take(levels(0.6)))
        play(chorus, 1.2)
        for singer in chorus.singers {
            #expect(singer.depth - (singer.spirit.shape.crownToEyes + singer.spirit.shape.eyeRadius) * singer.unit > 37, "Its eyes are out from under the menu bar")
            #expect(singer.depth + 62 < ChorusView.height, "Its level fits")
            #expect(abs(singer.volume.value - 0.6) < 0.01)
        }
        #expect(!chorus.take(Array(levels(0.6).dropLast())), "A speaker left: that's another group")
        play(chorus, 1)
        #expect(chorus.isOver)
        #expect(isStill || chorus.singers.allSatisfy { $0.depth < 10 }, "Back up out of sight")
        #expect(!chorus.take(levels(0.7)))
    }

    private func play(_ chorus: Chorus, _ seconds: Double) {
        for _ in 0..<Int(seconds * 60) {
            chorus.advance(by: 1 / 60)
        }
    }

    private func play(_ peek: Peek, _ seconds: Double) {
        for _ in 0..<Int(seconds * 60) {
            peek.advance(by: 1 / 60)
        }
    }
}
