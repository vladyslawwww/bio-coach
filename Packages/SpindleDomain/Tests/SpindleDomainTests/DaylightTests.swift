import Foundation
import SpindleDomain
import Testing

@Suite("Sunrise and sunset from the time zone")
struct DaylightTests {
    private func sun(_ zone: String, _ year: Int, _ month: Int, _ day: Int) throws -> Daylight {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let noon = DateComponents(year: year, month: month, day: day, hour: 12)
        return try Daylight(on: #require(calendar.date(from: noon)), calendar: calendar)
    }

    /// Almanac times, rounded to the minute.
    @Test("Close to the almanac", arguments: [
        ("Europe/Warsaw", 1, 1, 465.0, 933.0),
        ("Europe/Warsaw", 6, 21, 254, 1261),
        ("America/New_York", 3, 20, 420, 1148),
        ("Australia/Sydney", 12, 21, 341, 1205),
        ("Asia/Tokyo", 9, 23, 329, 1058),
    ])
    func almanac(zone: String, month: Int, day: Int, sunrise: Double, sunset: Double) throws {
        let sun = try sun(zone, 2026, month, day)
        #expect(abs(sun.sunrise - sunrise) < 12)
        #expect(abs(sun.sunset - sunset) < 12)
    }

    @Test("Where the sun stays up or down, there is still a day and a night")
    func polar() throws {
        #expect(try sun("Arctic/Longyearbyen", 2026, 6, 21) == Daylight(sunrise: 180, sunset: 1380))
        #expect(try sun("Arctic/Longyearbyen", 2026, 12, 21) == Daylight(sunrise: 600, sunset: 900))
    }

    @Test("Every time zone has a place, and a bare offset still gets a day around noon")
    func everyZone() throws {
        for zone in TimeZone.knownTimeZoneIdentifiers where !zone.hasPrefix("Antarctica") {
            let sun = try sun(zone, 2026, 3, 20)
            #expect(sun.sunrise > 300 && sun.sunrise < 560, "\(zone) rises at \(sun.sunrise)")
            #expect(sun.sunset - sun.sunrise > 700 && sun.sunset - sun.sunrise < 760, "\(zone)")
        }
        let offset = try sun("GMT+0300", 2026, 3, 20)
        #expect(abs(offset.sunrise - 364) < 5)
    }

    @Test("The minute is the one on the clock")
    func minute() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
        // 08:53 UTC is 10:53 in summer time.
        #expect(Daylight.minute(of: Date(timeIntervalSince1970: 1_760_000_000), calendar: calendar) == 653)
    }

    @Test("The sky is redrawn around dawn and dusk, always on the same day")
    func changes() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        let moments = Daylight.changes(on: date, calendar: calendar)
        let sun = Daylight(on: date, calendar: calendar)
        #expect(moments == moments.sorted())
        #expect(moments.count == 9)
        #expect(moments.allSatisfy { calendar.isDate($0, inSameDayAs: date) })
        let minutes = moments.map { Daylight.minute(of: $0, calendar: calendar) }
        #expect(minutes.contains(sun.sunrise.rounded(.up)))
        #expect(minutes.contains(sun.sunset.rounded(.up)))
    }

    @Test("On the day the clocks change, midnight and evening agree about the sun")
    func clockChange() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
        let midnight = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 29)))
        let evening = midnight + 20 * 3600
        #expect(Daylight(on: midnight, calendar: calendar) == Daylight(on: evening, calendar: calendar))
    }

    @Test("A fixed look ignores the sun, and only one look asks the device")
    func look() {
        #expect(SkyLook.day.keepsDark(isSystemDark: true) == nil)
        #expect(SkyLook.dark.keepsDark(isSystemDark: false) == true)
        #expect(SkyLook.light.keepsDark(isSystemDark: true) == false)
        #expect(SkyLook.system.keepsDark(isSystemDark: true) == true)
        #expect(SkyLook.system.keepsDark(isSystemDark: false) == false)
        #expect(Set(SkyLook.allCases.map(\.title)).count == 4)
    }
}
