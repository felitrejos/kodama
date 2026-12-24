import CoreGraphics
import Testing

struct PuppetTests {
    private let reach = -3.0...9.0

    /// Lets it move for `seconds`, and says where it has been and how hard it landed.
    private func play(_ puppet: inout Puppet, for seconds: Double) -> (frames: [Puppet], impacts: [Double]) {
        var frames: [Puppet] = []
        var impacts: [Double] = []
        for _ in 0..<Int(seconds * 120) {
            if let impact = puppet.advance(by: 1 / 120, within: reach) {
                impacts.append(impact)
            }
            frames.append(puppet)
        }
        return (frames, impacts)
    }

    @Test func everyPokeIsAnotherTrickAndEndsUprightAtHome() {
        var puppet = Puppet()
        var turns: [String] = []
        for _ in Puppet.Trick.allCases {
            puppet.poke(room: 2)
            let frames = play(&puppet, for: 2).frames
            #expect(frames.allSatisfy { $0.height <= 2 })
            #expect(!puppet.isMoving && puppet.x == 0 && puppet.roll == 0 && puppet.spin == 0)
            let (roll, spin) = (frames.map(\.roll).max()!, frames.map(\.spin).max()!)
            #expect([0, 2 * .pi].contains { abs($0 - max(roll, spin)) < 0.4 }, "Once around, or not at all")
            turns.append(roll > 1 ? "roll" : spin > 1 ? "spin" : "hop")
        }
        #expect(turns == ["hop", "spin", "roll"])
    }

    @Test func thrownItStaysInsideLandsHardAndHopsHome() {
        var puppet = Puppet()
        for frame in 0..<30 {
            puppet.hold(x: Double(frame) * 0.25, height: 3)
            _ = puppet.advance(by: 1 / 120, within: reach)
        }
        #expect(puppet.isHeld && puppet.height > 2.5 && puppet.velocity.x > 5)
        #expect(puppet.swing.value > 0.1, "Its foot trails behind")
        puppet.letGo()
        let (frames, impacts) = play(&puppet, for: 5)
        #expect(frames.allSatisfy { reach.contains($0.x) })
        #expect(impacts.first! > 0.4)
        #expect(impacts.count <= 2, "Hops on the way back are quiet")
        #expect(!puppet.isMoving && puppet.x == 0)
    }

    @Test func aPokeInTheAirDoesNothing() {
        var puppet = Puppet()
        puppet.poke(room: 2)
        _ = puppet.advance(by: 1 / 120, within: reach)
        let before = puppet.velocity.y
        puppet.poke(room: 2)
        #expect(puppet.velocity.y == before)
    }

    @MainActor @Test func onlyOneYouDroppedKnocksWhenItLands() {
        let play = Playground()
        func land() -> [Double] {
            (0..<600).compactMap { _ in play.advance("a", by: 1 / 120, within: reach) }
        }
        play.poke("a", room: 2)
        #expect(land().isEmpty)
        play.pickUp("a", at: CGPoint(x: 0, y: 1))
        play.carry(to: CGPoint(x: 0, y: 4), room: 3)
        for _ in 0..<60 {
            _ = play.advance("a", by: 1 / 120, within: reach)
        }
        play.lookAway()
        #expect(play.star == "a", "They watch it for as long as you carry it")
        play.letGo(falls: true)
        #expect(land().count == 1)
        #expect(play.grips.isEmpty && !play.isMoving)

        play.pickUp("a", at: .zero)
        play.carry(to: .zero, room: 3)
        play.letGo(falls: true)
        #expect(land().isEmpty, "Set down gently")
        play.poke("a", room: 2)
        #expect(land().isEmpty)

        play.pickUp("a", at: .zero)
        play.carry(to: CGPoint(x: 0, y: 2), room: 3)
        play.keep(only: ["b"])
        #expect(!play.isMoving && play.carried == nil, "Its speaker disconnected")
    }
}
