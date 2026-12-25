import Foundation
import Testing

struct ForestTests {
    @Test(arguments: [
        (6, 6, Art.Light.morning), (6, 9, .morning), (6, 10, .cool), (6, 18, .cool), (6, 19, .night), (6, 0, .night), (6, 5, .night),
        (12, 8, .snowMorning), (12, 14, .snow), (12, 22, .snowNight),
    ])
    func theForestFollowsTheDayAndTheYear(month: Int, hour: Int, light: Art.Light) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Pacific/Auckland"))
        let time = try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: 1, hour: hour)))
        #expect(ForestWeather(at: time, calendar: calendar).light == light)
    }
}
