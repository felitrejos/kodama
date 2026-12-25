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

    private func play(_ peek: Peek, _ seconds: Double) {
        for _ in 0..<Int(seconds * 60) {
            peek.advance(by: 1 / 60)
        }
    }
}
