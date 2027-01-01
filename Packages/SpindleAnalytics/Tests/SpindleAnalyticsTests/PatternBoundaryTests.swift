import Foundation
import SpindleDomain
import Testing

// WHITEBOX: Findings omit chance estimates and hide unmatched days from earlier scans.
@testable import SpindleAnalytics

@Suite("Pattern scan boundaries")
struct PatternBoundaryTests {
    @Test("A correlation of exactly three tenths gets a chance estimate")
    func minimumCorrelation() throws {
        // Each series has 20 high days centred on day 19.5, so neither trends over time.
        // They agree 26 times and disagree 14 times, for a correlation of 12/40.
        let first = [2, 3, 4, 5, 7, 9, 14, 16, 17, 18, 20, 22, 27, 28, 29, 30, 31, 33, 37, 38]
        let second = [2, 3, 4, 6, 7, 8, 11, 17, 18, 21, 22, 25, 26, 27, 28, 29, 31, 33, 34, 38]
        let days = Array(0 ..< 40)
        let link = try #require(PatternStatistics.link(
            days.map { first.contains($0) ? 1 : 0 },
            days.map { second.contains($0) ? 1 : 0 },
            days: days,
            isWeekend: Array(repeating: false, count: 40)
        ))
        #expect(abs(link.correlation - 0.3) < 1e-12)
        #expect(link.chance > 0 && link.chance < 1)
    }

    @Test("Bedtime logs count on waking, zero hours stay unknown and scans exclude unfinished days")
    func sleepHistory() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let snapshots = [6.0, 0, 8, 7, 9].enumerated().map { index, hours in
            DailyHealthSnapshot(
                id: "day-\(index)",
                day: Date(timeIntervalSinceReferenceDate: Double(index) * 86400),
                steps: 0,
                activeEnergyKcal: 0,
                sleep: SleepRecord(durationHours: hours, bedtimeHour24: 23)
            )
        }
        let input = PatternFinder.Input(
            snapshots: snapshots,
            sessions: [],
            caffeine: [],
            now: Date(timeIntervalSinceReferenceDate: 4.5 * 86400),
            calendar: calendar
        )
        #expect(input.snapshots == Array(snapshots.prefix(4)))
        let days = PatternDays(input)
        #expect(days.habits[.sleep] == [1: 6, 3: 8, 4: 7])
        let earlier = days.earlier(by: 1, than: 4)
        #expect(earlier.habits[.sleep] == [1: 6])
        #expect(earlier.outcomes[.sleep] == [1: 6])
    }
}
