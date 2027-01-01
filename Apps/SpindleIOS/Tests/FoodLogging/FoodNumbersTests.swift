import Foundation
import Testing

// WHITEBOX: the number helpers are app-internal.
@testable import SpindleFoodLogging

@Suite("Typed food numbers")
struct FoodNumbersTests {
    @Test("Reads a comma or a point, and nothing that is not an amount", arguments: [
        ("63", 63), (" 1,5 ", 1.5), ("1.5", 1.5), ("0", 0), ("", nil), ("-1", nil), ("inf", nil), (
            "1,5 g",
            nil
        ),
    ] as [(String, Double?)])
    func reads(text: String, value: Double?) {
        #expect(text.foodNumber == value)
    }

    @Test("A shown number reads back the same", arguments: [0, 0.25, 12.5, 1234])
    func roundTrip(value: Double) {
        #expect(value.foodInput.foodNumber == value)
    }

    @Test("Food goes on the day being filled in, at the present time of day") func dayAndTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        #expect(calendar.foodTime(on: calendar.startOfDay(for: now), now: now) == now)
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        #expect(calendar.foodTime(on: calendar.startOfDay(for: yesterday), now: now) == yesterday)
    }
}
