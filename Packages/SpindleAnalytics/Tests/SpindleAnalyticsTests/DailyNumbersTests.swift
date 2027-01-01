import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Today's numbers next to the usual ones")
struct DailyNumbersTests {
    private let now = Date(timeIntervalSince1970: 1_765_411_200)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func numbers(
        days: [DailyHealthSnapshot] = [],
        records: WellnessRoutineSnapshot = WellnessRoutineSnapshot(),
        goals: PillarGoalThresholds = .standard
    ) -> DailyNumbers {
        DailyNumbers(input: HistoricalAnalytics3DEngine.Input.fixture(
            days: days,
            wellness: records,
            now: now,
            calendar: calendar
        ), goals: goals)
    }

    @Test("Without a usual value, the reader's own goal is shown")
    func ownGoals() throws {
        let goals = try PillarGoalThresholds(dailyStepGoal: 4500, sleepHoursGoal: 8)
        #expect(numbers(goals: goals)["steps"]?.context == "Goal \(4500.formatted()) or more")
        #expect(numbers(goals: goals)["sleep"]?.context == "Goal 8 h or more")
    }

    private func day(
        _ offset: Int, steps: Int, energy: Int = 400, sleep: Double? = nil, heart: HeartMetrics? = nil
    ) -> DailyHealthSnapshot {
        let date = now.addingTimeInterval(Double(offset) * 86400)
        return DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar),
            day: date,
            steps: steps,
            activeEnergyKcal: energy,
            sleep: sleep.map { SleepRecord(durationHours: $0, bedtimeHour24: 22.5) },
            heart: heart
        )
    }

    @Test("Each number shows today's value, the 7-day average and the change")
    func changes() {
        let today = numbers(days: [
            day(
                -1,
                steps: 8000,
                energy: 400,
                sleep: 7,
                heart: HeartMetrics(restingHeartRateBpm: 58, hrvMilliseconds: 50)
            ),
            day(
                0,
                steps: 12000,
                energy: 600,
                sleep: 8,
                heart: HeartMetrics(restingHeartRateBpm: 54, hrvMilliseconds: 60)
            ),
        ])
        #expect(today["steps"]?.change == "up 20%")
        #expect(today["sleep"]?.value == "8.0 h")
        #expect(today["sleep"]?.context == "Usually 7.5 h")
        #expect(today["sleep"]?.change == "+0.5 h")
        #expect(today["hrv"]?.change == "+5 ms")
        #expect(today["rhr"]?.change == "-2 bpm")
        #expect(today["activeEnergy"]?.value == "600 kcal")
        #expect(today["activeEnergy"]?.change == "up 20%")
    }

    @Test("The usual value uses today and the 6 days before it")
    func week() {
        let inside = numbers(days: [day(-6, steps: 6000), day(0, steps: 10000)])
        let outside = numbers(days: [day(-7, steps: 6000), day(0, steps: 10000)])
        #expect(inside["steps"]?.change == "up 25%")
        #expect(outside["steps"]?.change == "no change")
        #expect(numbers(days: [day(-1, steps: 9000), day(0, steps: 3000)])["steps"]?.change == "down 50%")
    }

    @Test("Without data the numbers say so and claim no change")
    func noData() {
        let empty = numbers()
        #expect(empty.all.map(\.id) == [
            "steps", "sleep", "hrv", "rhr", "activeEnergy", "nutrition", "body", "caffeine",
        ])
        for id in ["steps", "sleep", "hrv", "rhr", "activeEnergy"] {
            #expect(empty[id]?.value == "No data")
            #expect(empty[id]?.change == nil)
        }
        #expect(empty["caffeine"]?.value == "0 mg")
        #expect(empty["unknown"] == nil)
    }

    @Test("Caffeine at the cap is within it, and one more is over", arguments: [
        (400, "Within cap"), (401, "+1 mg over"),
    ])
    func caffeineCap(milligrams: Int, change: String) throws {
        let logs = try [
            CaffeineIntakeLog(milligrams: milligrams, source: .espresso, loggedAt: now),
            CaffeineIntakeLog(milligrams: 90, source: .espresso, loggedAt: now.addingTimeInterval(-86400)),
        ]
        let number = numbers(records: WellnessRoutineSnapshot(caffeineLogs: logs))["caffeine"]
        #expect(number?.value == "\(milligrams) mg")
        #expect(number?.change == change)
    }
}
