import BioCoachCoach
import Foundation
import Testing

@Suite("Coach chart readings")
struct CoachChartReadingTests {
    private func calendar(_ zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    @Test(
        "Dates pair with values, sort by time, and keep their calendar day",
        arguments: ["Pacific/Auckland", "America/Los_Angeles", "Europe/Warsaw"]
    )
    func pairsAndSorts(zone: String) throws {
        let calendar = try calendar(zone)
        let readings = try #require(CoachChartReading.series(
            dates: ["2026-03-29", "2026-03-08"], values: [81.5, 82], calendar: calendar
        ))
        #expect(readings.map(\.value) == [82, 81.5])
        #expect(readings.map { calendar.component(.day, from: $0.date) } == [8, 29])
        #expect(readings.map { calendar.component(.hour, from: $0.date) } == [12, 12])
    }

    @Test("Readings that do not line up or parse give no chart")
    func rejectsUnusableReadings() throws {
        let calendar = try calendar("Europe/Warsaw")
        let cases: [([String], [Double])] = [
            ([], []),
            (["2026-03-08"], [1, 2]),
            (["2026-03-08"], [.nan]),
            (["2026-03-08"], [.infinity]),
            (["8 March"], [1]),
            (["2026-13-40"], [1]),
            (["2026-03-08T10:00:00Z"], [1]),
        ]
        for (dates, values) in cases {
            #expect(CoachChartReading.series(dates: dates, values: values, calendar: calendar) == nil)
        }
    }

    @Test("Bars keep their order and scale from zero to the largest amount")
    func barsScaleFromZero() throws {
        let bars = try #require(CoachChartBar.series(labels: ["Chest", "Back", "Legs"], values: [5, 20, 0]))
        #expect(bars.map(\.label) == ["Chest", "Back", "Legs"])
        #expect(bars.map(\.value) == [5, 20, 0])
        #expect(bars.map(\.fraction) == [0.25, 1, 0])
        #expect(CoachChartBar.series(labels: ["Rest"], values: [0])?.map(\.fraction) == [0])
    }

    @Test("Amounts that would mislead give no bars")
    func rejectsUnusableBars() {
        #expect(CoachChartBar.series(labels: [], values: []) == nil)
        #expect(CoachChartBar.series(labels: ["A", "B"], values: [1]) == nil)
        #expect(CoachChartBar.series(labels: ["A", "A"], values: [1, 2]) == nil)
        #expect(CoachChartBar.series(labels: ["A", "B"], values: [1, -2]) == nil)
        #expect(CoachChartBar.series(labels: ["A"], values: [.nan]) == nil)
    }
}
