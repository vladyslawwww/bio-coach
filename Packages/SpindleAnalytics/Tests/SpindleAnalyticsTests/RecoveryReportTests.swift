import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Recovery report")
struct RecoveryReportTests {
    @Test("Recovery days are drawn oldest first, whatever order they arrive in")
    func recoveryDaysInOrder() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = Date(timeIntervalSince1970: 1_735_600_000)
        let days = [1, 3, 0, 2].map { ago in
            let day = now - Double(ago) * 86400
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
                day: day,
                steps: 0,
                activeEnergyKcal: 0
            )
        }
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            days: days,
            now: now,
            calendar: calendar
        )
        let report = HistoricalAnalytics3DEngine.buildReport(lens: .recovery, range: .week, input: input)
        #expect(report.trendSeries.map(\.date) == days.map(\.day).sorted())
        #expect(report.trendSeries.count == 4)
    }
}
