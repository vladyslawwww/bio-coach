import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("What a wanted result asks for")
struct GoalPlanTests {
    private let now = Date(timeIntervalSince1970: 1_760_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    private func body(
        _ weight: Double = 80, height: Double? = nil, measured: Double? = nil
    ) -> GoalPlan.Body {
        GoalPlan.Body(weightKg: weight, waistCm: 90, heightCm: height, measuredKcal: measured)
    }

    private func goal(
        _ measure: BodyGoal.Measure = .weight, from start: Double = 80, to target: Double, pace: Double
    ) throws -> BodyGoal {
        try BodyGoal(measure: measure, start: start, startedOn: now, target: target, pacePerWeek: pace)
    }

    @Test("Losing stops at 1% of body weight a week, and gaining at 0.5%")
    func paceLimits() {
        let loss = GoalPlan.fastestPace(losing: true, body: body())
        #expect(abs(loss.pace - 0.8) < 0.0001)
        #expect(loss.limit == .muscle)
        let gain = GoalPlan.fastestPace(losing: false, body: body())
        #expect(abs(gain.pace - 0.4) < 0.0001)
        #expect(gain.limit == .fatGain)
    }

    @Test("Losing slows down sooner when food would fall under the daily minimum")
    func foodLimit() {
        let small = GoalPlan.fastestPace(losing: true, body: body(60, measured: 1585))
        #expect(abs(small.pace - 0.35) < 0.0001)
        #expect(small.limit == .food)
        #expect(GoalPlan.fastestPace(losing: true, body: body(60, measured: 1100)).pace == 0)
    }

    @Test("A weight goal stays at or above a BMI of 18.5 once height is known")
    func lowestTarget() throws {
        let tall = body(80, height: 180)
        #expect(GoalPlan.lowestTarget(.weight, body: tall) == 60)
        #expect(GoalPlan.lowestTarget(.waist, body: tall) == nil)
        #expect(GoalPlan.lowestTarget(.weight, body: body()) == nil)
        #expect(try GoalPlan.allows(goal(to: 60, pace: 0.5), body: tall))
        #expect(try !GoalPlan.allows(goal(to: 59.5, pace: 0.5), body: tall))
        #expect(try GoalPlan.allows(goal(from: 55, to: 58, pace: 0.1), body: body(55, height: 180)))
    }

    @Test("A goal at the fastest pace is allowed, and a faster one is not")
    func allows() throws {
        #expect(try GoalPlan.allows(goal(to: 75, pace: 0.8), body: body()))
        #expect(try !GoalPlan.allows(goal(to: 75, pace: 0.85), body: body()))
        #expect(try GoalPlan.allows(goal(to: 85, pace: 0.4), body: body()))
        #expect(try !GoalPlan.allows(goal(to: 85, pace: 0.45), body: body()))
    }

    @Test("Calories start from what the logs show, and from 30 a kilogram before that")
    func food() throws {
        let guess = try GoalPlan.food(for: goal(to: 75, pace: 0.5), body: body())
        #expect(guess.caloriesKcal == 1850)
        #expect(guess.proteinGrams == 145)
        let measured = try GoalPlan.food(for: goal(to: 82, pace: 0.2), body: body(measured: 2600))
        #expect(measured.caloriesKcal == 2800)
        #expect(measured.proteinGrams == 130)
        #expect(try GoalPlan.food(for: goal(to: 80, pace: 0), body: body(measured: 2600))
            .caloriesKcal == 2600)
        let least = try GoalPlan.food(for: goal(to: 75, pace: 0.8), body: body(measured: 1300))
        #expect(least.caloriesKcal == 1250)
        #expect(GoalPlan.food(for: nil, body: body(40, measured: 900)).caloriesKcal == 1200)
    }

    @Test("Food slows a pace that became too fast, and holds once the target is reached")
    func foodFollowsTheBody() throws {
        let plan = try goal(from: 100, to: 75, pace: 1)
        #expect(GoalPlan.food(for: plan, body: body(100)).caloriesKcal == 1900)
        #expect(GoalPlan.food(for: plan, body: body(80)).caloriesKcal == 1500)
        #expect(GoalPlan.food(for: plan, body: body(74.8)).caloriesKcal == 2250)
    }

    @Test("Nobody underweight is offered a loss, and targets stay in a human range")
    func underweightAndRange() throws {
        let thin = body(50, height: 175)
        #expect(GoalPlan.fastestPace(losing: true, body: thin).limit == .underweight)
        #expect(try !GoalPlan.allows(goal(.waist, from: 90, to: 85, pace: 0.05), body: thin))
        #expect(try GoalPlan.allows(goal(.waist, from: 90, to: 85, pace: 0.05), body: body()))
        #expect(try !GoalPlan.allows(goal(.waist, from: 90, to: 49, pace: 0.05), body: body()))
        #expect(try !GoalPlan.allows(goal(to: 29, pace: 0.05), body: body()))
        #expect(try !GoalPlan.allows(goal(to: 301, pace: 0.05), body: body()))
        #expect(try GoalPlan.allows(goal(from: 50, to: 50, pace: 0), body: thin))
    }

    @Test("Protein and the first guess stop growing at a BMI of 30")
    func proteinCap() throws {
        let food = try GoalPlan.food(for: goal(from: 150, to: 120, pace: 1), body: body(150, height: 180))
        #expect(food.proteinGrams == 175)
        #expect(body(150, height: 180).maintenanceKcal == 2916)
    }

    @Test("The expected dates sit around the plan and move with what is left")
    func dates() throws {
        let plan = try goal(to: 75, pace: 0.5)
        let dates = try #require(
            GoalPlan.expectedDates(for: plan, from: 80, now: now, calendar: calendar)
        )
        let today = calendar.startOfDay(for: now)
        #expect(calendar.dateComponents([.day], from: today, to: dates.lowerBound).day == 63)
        #expect(calendar.dateComponents([.day], from: today, to: dates.upperBound).day == 91)
        #expect(GoalPlan.expectedDates(for: plan, from: 75, now: now, calendar: calendar) == nil)
        let gain = try goal(to: 82, pace: 0.2)
        #expect(GoalPlan.expectedDates(for: gain, from: 81, now: now, calendar: calendar) != nil)
        let hold = try goal(to: 80, pace: 0)
        #expect(GoalPlan.expectedDates(for: hold, from: 78, now: now, calendar: calendar) == nil)
    }

    private func input(
        snapshots: [DailyHealthSnapshot] = [],
        workouts: [WorkoutSession] = [],
        readings: [(BodyMeasurementKind, [Int: Double])] = []
    ) throws -> HistoricalAnalytics3DEngine.Input {
        var checkIns: [MeasurementCheckIn] = []
        for (kind, values) in readings {
            for (offset, value) in values {
                let id = UUID()
                let reading = try BodyMeasurementReading(
                    checkInID: id,
                    kind: kind,
                    value: value,
                    recordedAt: day(offset),
                    source: .manualEntry
                )
                checkIns.append(MeasurementCheckIn(id: id, scheduledAt: day(offset), readings: [reading]))
            }
        }
        return .init(
            workouts: workouts,
            healthSnapshots: snapshots,
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
            cardio: [],
            referenceDate: now,
            calendar: calendar
        )
    }

    private func day(_ offset: Int) -> Date {
        now.addingTimeInterval(Double(offset) * 86400)
    }

    @Test("The body is the average of the newest week, and there is none without a weight")
    func latestBody() throws {
        #expect(try GoalPlan.Body(input: input(readings: [(.height, [-1: 180])])) == nil)
        let body = try GoalPlan.Body(input: input(readings: [
            (.weight, [-9: 90, -8: 82, -2: 80, 3: 70]),
            (.waist, [-2: 88]),
            (.height, [-40: 180]),
        ]))
        #expect(body == GoalPlan.Body(weightKg: 81, waistCm: 88, heightCm: 180, measuredKcal: nil))
        #expect(body?.value(.weight) == 81)
        #expect(body?.value(.waist) == 88)
    }

    private func snapshot(
        _ offset: Int, steps: Int? = nil, sleep: Double? = nil, mood: Bool = false
    ) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: day(offset), calendar: calendar),
            day: calendar.startOfDay(for: day(offset)),
            steps: steps ?? 0,
            activeEnergyKcal: 0,
            sleep: sleep.map { SleepRecord(durationHours: $0, bedtimeHour24: 23) },
            mood: mood ? MoodCheckIn(moodScore: 3, energyScore: 3, stressScore: 3) : nil,
            hasMeasuredSteps: steps != nil
        )
    }

    @Test("Goals are compared with the last four weeks, without today")
    func baseline() throws {
        // Thursday. The last whole week starts ten days back.
        let baseline = try GoalBaseline(input: input(snapshots: [
            snapshot(0, steps: 20000, mood: true),
            snapshot(-1, steps: 6000, sleep: 7),
            snapshot(-4, sleep: 0, mood: true),
            snapshot(-10, mood: true),
            snapshot(-28, steps: 4000, sleep: 6),
            snapshot(-29, steps: 90000, sleep: 12),
        ]))
        #expect(baseline.averageSteps == 5000)
        #expect(baseline.averageSleepHours == 6.5)
        #expect(baseline.checkInDays == [2, 0, 0, 0])
        #expect(baseline.trainingDays == [0, 0, 0, 0])
    }

    @Test("Advice says what was already done and offers a smaller step", arguments: [
        (5000, "Your average is 5,000. You already do this."),
        (6250, "Your average is 5,000. This is a little more."),
        (6500, "Your average is 5,000. 6,000 is an easier next step."),
    ])
    func stepAdvice(goal: Int, expected: String) throws {
        let baseline = try GoalBaseline(input: input(snapshots: [snapshot(-1, steps: 5000, sleep: 6.5)]))
        let advice = try baseline.advice(for: .movement, goal: PillarGoalThresholds(dailyStepGoal: goal))
        #expect(advice.filter(\.isNumber) == expected.filter(\.isNumber))
        #expect(advice.suffix(12) == expected.suffix(12))
        let low = try GoalBaseline(input: input(snapshots: [snapshot(-1, steps: 2200)]))
        #expect(try low.advice(for: .movement, goal: PillarGoalThresholds(dailyStepGoal: 3000))
            .hasSuffix("This is a step up."))
    }

    @Test("Sleep advice never calls too little sleep enough")
    func sleepAdvice() throws {
        let baseline = try GoalBaseline(input: input(snapshots: [snapshot(-1, sleep: 6.5)]))
        func advice(_ hours: Double) throws -> String {
            try baseline.advice(for: .sleep, goal: PillarGoalThresholds(sleepHoursGoal: hours))
        }
        #expect(try advice(7.5) == "You average 6 h 30 min. That is 1 h more.")
        let rested = try GoalBaseline(input: input(snapshots: [snapshot(-1, sleep: 7.5)]))
        #expect(rested.advice(for: .sleep, goal: .standard) == "You average 7 h 30 min. You already do this.")
        let met = try rested.advice(for: .sleep, goal: PillarGoalThresholds(sleepHoursGoal: 7.5))
        #expect(met == "You average 7 h 30 min. You already do this.")
        #expect(try advice(6.8) == "You average 6 h 30 min. Most adults need 7 hours or more.")
        #expect(try advice(6.5) == "You average 6 h 30 min. Most adults need 7 hours or more.")
        let unknown = try GoalBaseline(input: input())
        #expect(unknown.advice(for: .sleep, goal: .standard) == "Most adults need 7 hours or more.")
        #expect(unknown.advice(for: .movement, goal: .standard).hasPrefix("Most of the benefit"))
        #expect(unknown.advice(for: .strength, goal: .standard).hasSuffix("2 is a good start."))
        #expect(unknown.advice(for: .mind, goal: .standard).hasSuffix("3 is a good start."))
    }

    @Test("Weekly advice counts the weeks that reached the goal", arguments: [
        (1, "You did this in each of the last 4 weeks."),
        (2, "You did this in 1 of the last 4 weeks."),
        (3, "Your best of the last 4 weeks was 2."),
    ])
    func weeklyAdvice(target: Int, expected: String) throws {
        let days = [-4, -5, -11, -18, -25].map { snapshot($0, mood: true) }
        let baseline = try GoalBaseline(input: input(snapshots: days))
        let goal = try PillarGoalThresholds(weeklyCheckInTarget: target)
        #expect(baseline.advice(for: .mind, goal: goal) == expected)
    }
}
