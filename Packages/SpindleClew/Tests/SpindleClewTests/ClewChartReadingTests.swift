import Foundation
import SpindleClew
import Testing

@Suite("Clew chart readings")
struct ClewChartReadingTests {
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
        let readings = try #require(ClewChartReading.series(
            dates: ["2026-03-29", "2026-03-08"], values: [81.5, 82], calendar: calendar
        ))
        #expect(readings.map(\.value) == [82, 81.5])
        #expect(readings.map { calendar.component(.day, from: $0.date) } == [8, 29])
        #expect(readings.map { calendar.component(.hour, from: $0.date) } == [12, 12])
    }

    @Test("A leap day is a real date and the largest allowed value still draws")
    func acceptsEdges() throws {
        let calendar = try calendar("Europe/Warsaw")
        #expect(ClewChartReading.series(dates: ["2028-02-29"], values: [1e9], calendar: calendar)?
            .count == 1)
    }

    @Test("A chart holds up to 1000 readings")
    func readingLimit() throws {
        let calendar = try calendar("Europe/Warsaw")
        func count(_ readings: Int) -> Int? {
            ClewChartReading.series(
                dates: Array(repeating: "2026-03-08", count: readings),
                values: Array(repeating: 1, count: readings),
                calendar: calendar
            )?.count
        }
        #expect(count(1000) == 1000)
        #expect(count(1001) == nil)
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
            (["2026-02-30"], [1]),
            (["2025-02-29"], [1]),
            (["2026-01-5 "], [1]),
            (["2026-03-08", "2026-03-09"], [-1e308, 1e308]),
            (Array(repeating: "2026-03-08", count: 1001), Array(repeating: 1, count: 1001)),
        ]
        for (dates, values) in cases {
            #expect(ClewChartReading.series(dates: dates, values: values, calendar: calendar) == nil)
        }
    }

    @Test("Bars keep their order and scale from zero to the largest amount")
    func barsScaleFromZero() throws {
        let bars = try #require(ClewChartBar.series(labels: ["Chest", "Back", "Legs"], values: [5, 20, 0]))
        #expect(bars.map(\.label) == ["Chest", "Back", "Legs"])
        #expect(bars.map(\.value) == [5, 20, 0])
        #expect(bars.map(\.fraction) == [0.25, 1, 0])
        #expect(ClewChartBar.series(labels: ["Rest"], values: [0])?.map(\.fraction) == [0])
    }

    @Test("Amounts that would mislead give no bars")
    func rejectsUnusableBars() {
        #expect(ClewChartBar.series(labels: [], values: []) == nil)
        #expect(ClewChartBar.series(labels: ["A", "B"], values: [1]) == nil)
        #expect(ClewChartBar.series(labels: ["A", "A"], values: [1, 2]) == nil)
        #expect(ClewChartBar.series(labels: ["A", "B"], values: [1, -2]) == nil)
        #expect(ClewChartBar.series(labels: ["A"], values: [.nan]) == nil)
        #expect(ClewChartBar.series(labels: ["A"], values: [1e308]) == nil)
        let many = (0 ..< 25).map(String.init)
        #expect(ClewChartBar.series(labels: many, values: many.map { _ in 1 }) == nil)
        #expect(ClewChartBar.series(labels: many.dropLast(), values: many.dropLast().map { _ in
            1
        })?.count == 24)
    }
}
