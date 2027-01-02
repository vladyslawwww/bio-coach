import Foundation
import SpindleDomain
import SpindleTestSupport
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
            cardio: [],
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

    @Test("Bedtimes past midnight rank later than late-evening bedtimes")
    func bedtimeWrapsMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let snapshots = [22.5, 1.0].enumerated().map { index, hour in
            DailyHealthSnapshot(
                id: "day-\(index)",
                day: Date(timeIntervalSinceReferenceDate: Double(index) * 86400),
                steps: 0,
                activeEnergyKcal: 0,
                sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: hour)
            )
        }
        let input = PatternFinder.Input(
            snapshots: snapshots,
            sessions: [],
            cardio: [],
            caffeine: [],
            now: Date(timeIntervalSinceReferenceDate: 3 * 86400),
            calendar: calendar
        )
        let bedtimes = PatternDays(input).habits[.bedtime]
        #expect(bedtimes?[1] == 10.5)
        #expect(bedtimes?[2] == 13.0)
    }

    @Test("A 25-hour fall-back day keeps its late event, while a multi-day gap does not")
    func loggedDayDistinguishesDSTFromGap() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let day0 = Date(timeIntervalSinceReferenceDate: 0)
        let day1DST = Date(timeIntervalSinceReferenceDate: 25 * 3600)
        let day3Gap = Date(timeIntervalSinceReferenceDate: 3 * 86400)
        let snap0 = DailyHealthSnapshot(id: "2001-01-01", day: day0, steps: 0, activeEnergyKcal: 0)
        let snap1 = DailyHealthSnapshot(id: "2001-01-02", day: day1DST, steps: 0, activeEnergyKcal: 0)
        let snap3 = DailyHealthSnapshot(id: "2001-01-04", day: day3Gap, steps: 0, activeEnergyKcal: 0)
        let eventAt24h30 = Date(timeIntervalSinceReferenceDate: 24.5 * 3600)

        let dstClock = DayClock(calendar: calendar, snapshots: [snap0, snap1])
        #expect(dstClock.loggedDays(eventAt24h30) == [dstClock.day(of: snap0)])

        let gapClock = DayClock(calendar: calendar, snapshots: [snap0, snap3])
        #expect(gapClock.loggedDays(eventAt24h30) == [gapClock.day(of: eventAt24h30)])
    }

    @Test("Ranks preserve ascending order and evenSplit keeps the median on ties")
    func ranksAndSplitBoundaries() {
        #expect(PatternStatistics.ranks([10, 30, 20, 20]) == [0, 3, 1.5, 1.5])
        #expect(PatternStatistics.evenSplit([1, 2, 2, 3]) == 2)
        #expect(PatternStatistics.evenSplit([1, 2, 3, 3, 3]) == 2)
    }

    @Test("Strong day-to-day autocorrelation widens the chance estimate")
    func neighbourMemoryPenalizesAutocorrelation() throws {
        // Two step functions that stay constant for 8-day stretches have high lag-1..3 similarity.
        let days = Array(0 ..< 64)
        let first = days.map { ($0 / 8).isMultiple(of: 2) ? 1.0 : 0.0 }
        let second = days.map { index -> Double in
            let block = (index / 8).isMultiple(of: 2) ? 1.0 : 0.0
            return index % 5 == 0 ? 1.0 - block : block
        }
        let link = try #require(PatternStatistics.link(
            first, second, days: days, isWeekend: Array(repeating: false, count: days.count)
        ))
        #expect(link.correlation > 0.4)
        #expect(link.chance > 0.05)
    }

    @Test("Stronger correlations are returned ahead of weaker ones")
    func findingsAreOrderedByStrength() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        var rng = SeededGenerator(seed: 42)
        let snapshots = (0 ..< 90).map { (day: Int) -> DailyHealthSnapshot in
            let longSleep = rng.nextDouble(in: 0 ... 1) > 0.5
            let moodAgrees = rng.nextDouble(in: 0 ... 1) > 0.2 ? longSleep : !longSleep
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(
                    for: Date(timeIntervalSinceReferenceDate: Double(day) * 86400),
                    calendar: calendar
                ),
                day: Date(timeIntervalSinceReferenceDate: Double(day) * 86400),
                steps: 6000,
                activeEnergyKcal: 400,
                sleep: SleepRecord(
                    durationHours: longSleep ? 8.2 : 6.0,
                    bedtimeHour24: 23,
                    attributedToWakeDay: true
                ),
                mood: MoodCheckIn(
                    moodScore: moodAgrees ? 5 : 2,
                    energyScore: longSleep ? 5 : 2,
                    stressScore: 2
                )
            )
        }
        let input = PatternFinder.Input(
            snapshots: snapshots,
            sessions: [],
            cardio: [],
            caffeine: [],
            now: Date(timeIntervalSinceReferenceDate: 91 * 86400),
            calendar: calendar
        )
        let found = PatternFinder().patterns(in: input)
        #expect(found.count >= 2)
        #expect(found.first?.id == "sleep-energy")
    }
}
