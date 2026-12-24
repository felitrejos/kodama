import KodamaCore
import Testing

struct SettlingTests {
    /// Heard from one Bluetooth speaker on two starts.
    private let first = SettlingCurve([
        .init(time: 20, latency: 0.1896), .init(time: 36, latency: 0.2018), .init(time: 63, latency: 0.2214),
        .init(time: 90, latency: 0.2314), .init(time: 116, latency: 0.2326), .init(time: 164, latency: 0.2326),
    ])!

    @Test func aSpeakerThatSettledBeforeIsMadeUpForFromTheStart() throws {
        let settling = Settling(curves: ["bluetooth": first])
        let again = [(20, 0.1941), (36, 0.2060), (63, 0.2260), (90, 0.2302)]
        for (time, latency) in again {
            let lead = settling.leads(at: Double(time))["bluetooth", default: 0]
            #expect(abs(latency + lead - 0.2314) < 0.006, "at \(time) s")
        }
        #expect(settling.leads(at: 120).isEmpty)
    }

    @Test func listensWhereTheSpeakerShouldBe() throws {
        var settling = Settling(curves: ["bluetooth": first])
        #expect(try #require(settling.expected("bluetooth", at: 40)).contains(0.206))
        #expect(settling.expected("airplay", at: 40) == nil)

        settling.note(.init(time: 10, latency: 0.19), for: "airplay", isBelieved: true)
        let range = try #require(settling.expected("airplay", at: 35))
        #expect(range.contains(0.19 + 0.025), "It may still be creeping")
        #expect(!range.contains(0.3))
        settling.note(nil, for: "airplay", isBelieved: false)
        #expect(settling.expected("airplay", at: 60) != nil)
        settling.note(nil, for: "airplay", isBelieved: false)
        #expect(settling.expected("airplay", at: 80) == nil, "It must have moved")
    }

    @Test func remembersHowASpeakerSettledOnceItHolds() throws {
        var settling = Settling<String>()
        settling.note(.init(time: 20, latency: 0.19), for: "bluetooth", isBelieved: false)
        for point in first.points.dropFirst().dropLast(2) {
            settling.note(point, for: "bluetooth", isBelieved: true)
            #expect(settling.settled(at: point.time) == nil)
        }
        settling.note(.init(time: 102, latency: 0.232), for: "bluetooth", isBelieved: true)
        let curve = try #require(settling.settled(at: 102)?["bluetooth"])
        #expect(curve.points.count == 5, "The one it doubted at first counts too")
        #expect(curve.settled == 0.232)
        #expect(curve.duration == 90)
    }

    @Test func aSpeakerThatMovesLongAfterItSettledIsNotSettling() throws {
        var settling = Settling<String>()
        for point in first.points + [.init(time: 200, latency: 0.2326), .init(time: 2400, latency: 0.2576), .init(time: 2420, latency: 0.2576)] {
            settling.note(point, for: "bluetooth", isBelieved: true)
        }
        #expect(try #require(settling.settled(at: 2420)?["bluetooth"]).duration < 120)
        #expect(try #require(settling.expected("bluetooth", at: 2430)).contains(0.2576), "It still listens where it is now")
    }

    @Test func eachStartRefinesTheCurve() throws {
        let second = try #require(SettlingCurve([.init(time: 8, latency: 0.182), .init(time: 37, latency: 0.205), .init(time: 95, latency: 0.2336), .init(time: 110, latency: 0.2336)]))
        let both = first.updated(with: second)
        #expect(both.points.map(\.time) == [8, 20, 37, 63, 90, 110], "One point is enough once it holds")
        #expect(both.settled == 0.2336)
        #expect(abs(both.latency(at: 63) - 0.2224) < 1e-9, "Older points move with where it settles now")
    }

    @Test func aStartHeardLateKeepsWhatWasKnown() throws {
        let late = try #require(SettlingCurve([.init(time: 600, latency: 0.2336), .init(time: 616, latency: 0.2336)]))
        let both = first.updated(with: late)
        #expect(abs(both.latency(at: 20) - 0.1906) < 1e-9)
        #expect(both.settled == 0.2336)
        #expect((1...200).reduce(both) { curve, day in
            curve.updated(with: SettlingCurve([.init(time: Double(day) * 90, latency: 0.23), .init(time: Double(day) * 90 + 16, latency: 0.23)])!)
        }.points.count < 12, "It doesn't grow with every start")
    }

    @Test func aSpeakerThatNeverMovesNeedsNothing() throws {
        let curve = try #require(SettlingCurve([.init(time: 12, latency: 0.18), .init(time: 30, latency: 0.181)]))
        #expect(curve.duration == 0)
        #expect(Settling(curves: ["airplay": curve]).leads(at: 5).isEmpty)
    }
}
