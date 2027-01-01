import Foundation
import SpindleDomain
import Testing

// WHITEBOX: Which source wins is decided before anything public is built
@testable import SpindleSync

struct SleepStageSourceTests {
    @Test("Sleep stages come from the source with the most detail, whatever its name")
    func sleepStageSource() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let wakeDayStart = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_760_000_000))
        func stage(_ stage: SleepStageKind, from start: Double, to end: Double, by source: String)
            -> SleepSampleInterval
        {
            SleepSampleInterval(
                startDate: wakeDayStart + start * 3600,
                endDate: wakeDayStart + end * 3600,
                stage: stage,
                sourceBundle: source
            )
        }
        let record = try #require(HealthKitSleepQuery.computeSleepRecord(
            from: [
                stage(.asleepCore, from: 0, to: 6, by: "a.phone"),
                stage(.asleepCore, from: 0, to: 4, by: "z.watch"),
                stage(.asleepDeep, from: 4, to: 6, by: "z.watch"),
            ],
            wakeDayStart: wakeDayStart,
            calendar: calendar
        ))
        #expect(record.stageTotals?.coreMinutes == 240)
        #expect(record.stageTotals?.deepMinutes == 120)

        // Equal detail: the same source every time, not whichever comes first.
        for names in [["a.phone", "z.watch"], ["z.watch", "a.phone"]] {
            let tied = try #require(HealthKitSleepQuery.computeSleepRecord(
                from: names.map { stage(.asleepCore, from: 0, to: $0 == "a.phone" ? 6 : 4, by: $0) },
                wakeDayStart: wakeDayStart,
                calendar: calendar
            ))
            #expect(tied.stageTotals?.coreMinutes == 360)
        }
    }
}
