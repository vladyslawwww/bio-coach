public import Foundation
public import SpindleDomain

/// Goals being edited. Every change stays inside the limits, so nothing on the screen can be refused later.
public struct GoalDraft: Equatable, Sendable {
    public let saved: GoalSettings
    public let body: GoalPlan.Body?
    private let now: Date
    public var steps: Int
    public var workouts: Int
    public var checkIns: Int
    public var sleepHours: Double
    public private(set) var result: BodyGoal?
    public private(set) var food: NutritionDailyTarget?

    public init(saved: GoalSettings, body: GoalPlan.Body?, now: Date) {
        self.saved = saved
        self.body = body
        self.now = now
        result = saved.result
        food = saved.food
        steps = saved.pillars.dailyStepGoal
        workouts = saved.pillars.weeklyWorkoutTarget
        checkIns = saved.pillars.weeklyCheckInTarget
        sleepHours = saved.pillars.sleepHoursGoal
    }

    /// Where the measure stands today.
    public var current: Double? {
        result.flatMap { body?.value($0.measure) }
    }

    public var fastest: (pace: Double, limit: GoalPlan.Limit)? {
        guard let body, let result, let current, result.target != current else { return nil }
        return GoalPlan.fastestPace(losing: result.target < current, body: body)
    }

    public var targetRange: ClosedRange<Double> {
        guard let body, let result else { return 0 ... 0 }
        switch result.measure {
        case .weight: return (GoalPlan.lowestTarget(.weight, body: body) ?? 30) ... 300
        case .waist: return 50 ... 200
        }
    }

    public mutating func choose(_ measure: BodyGoal.Measure?) {
        guard let measure, let body, let value = body.value(measure) else {
            result = nil
            food = saved.food
            return
        }
        set(measure, target: value, pace: 0, current: value)
    }

    /// To the next half kilogram or centimetre, so targets are round numbers.
    public mutating func stepTarget(up: Bool) {
        guard let target = result?.target else { return }
        let halves = target * 2
        setTarget((up ? (halves + 0.01).rounded(.up) : (halves - 0.01).rounded(.down)) / 2)
    }

    private mutating func setTarget(_ target: Double) {
        guard let body, let result, let current else { return }
        let bounded = min(max(target, targetRange.lowerBound), targetRange.upperBound)
        guard bounded != current
        else { return set(result.measure, target: current, pace: 0, current: current) }
        let losing = bounded < current
        let fastest = GoalPlan.fastestPace(losing: losing, body: body).pace
        // Half the limit is easy to live with, so it is where a new goal starts.
        let keeps = result.pacePerWeek > 0 && (result.target < result.start) == losing
        let wanted = keeps ? result.pacePerWeek : max(GoalPlan.paceStep, Self.stepped(fastest / 2))
        guard fastest >= GoalPlan.paceStep else {
            return set(result.measure, target: current, pace: 0, current: current)
        }
        set(result.measure, target: bounded, pace: min(wanted, fastest), current: current)
    }

    public mutating func setPace(_ pace: Double) {
        guard let result, let current, let fastest else { return }
        let bounded = min(max(Self.stepped(pace), GoalPlan.paceStep), fastest.pace)
        set(result.measure, target: result.target, pace: bounded, current: current)
    }

    private static func stepped(_ pace: Double) -> Double {
        (pace / GoalPlan.paceStep).rounded() * GoalPlan.paceStep
    }

    private mutating func set(_ measure: BodyGoal.Measure, target: Double, pace: Double, current: Double) {
        guard let body else { return }
        do {
            let goal = try BodyGoal(
                measure: measure, start: current, startedOn: now, target: target, pacePerWeek: pace
            )
            result = goal
            let plan = GoalPlan.food(for: goal, body: body)
            food = NutritionDailyTarget(
                caloriesKcal: plan.caloriesKcal,
                proteinGrams: plan.proteinGrams,
                carbsGrams: saved.food?.carbsGrams,
                fatGrams: saved.food?.fatGrams
            )
        } catch {
            result = saved.result
        }
    }

    /// What food would be if it were worked out again today. Nil when it would not really change.
    public var correctedFood: NutritionDailyTarget? {
        guard let body, let result, body.measuredKcal != nil else { return nil }
        let plan = GoalPlan.food(for: result, body: body)
        guard let food, abs(plan.caloriesKcal - food.caloriesKcal) >= 100 else { return nil }
        return plan
    }

    public mutating func useCorrectedFood() {
        food = correctedFood.map {
            NutritionDailyTarget(
                caloriesKcal: $0.caloriesKcal,
                proteinGrams: $0.proteinGrams,
                carbsGrams: food?.carbsGrams,
                fatGrams: food?.fatGrams
            )
        } ?? food
    }

    public func settings() throws -> GoalSettings {
        try GoalSettings(result: result, pillars: pillars(), food: food)
    }

    public func pillars() throws -> PillarGoalThresholds {
        try PillarGoalThresholds(
            dailyStepGoal: steps,
            sleepHoursGoal: sleepHours,
            proteinTargetRatio: saved.pillars.proteinTargetRatio,
            hydrationTargetRatio: saved.pillars.hydrationTargetRatio,
            weeklyWorkoutTarget: workouts,
            weeklyCheckInTarget: checkIns
        )
    }

    public var isChanged: Bool {
        result != saved.result || food != saved.food || steps != saved.pillars.dailyStepGoal
            || workouts != saved.pillars.weeklyWorkoutTarget || checkIns != saved.pillars.weeklyCheckInTarget
            || sleepHours != saved.pillars.sleepHoursGoal
    }
}
