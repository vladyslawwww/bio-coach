public import Foundation
public import SpindleDomain

/// Goals being edited. Every change stays inside the limits, so nothing on the screen can be refused later.
public struct GoalDraft: Equatable, Sendable {
    public private(set) var saved: GoalSettings
    public private(set) var body: GoalPlan.Body?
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

    /// Takes in what changed outside the screen and keeps what was edited on it.
    public mutating func refresh(saved: GoalSettings, body: GoalPlan.Body?) {
        var next = Self(saved: saved, body: body, now: now)
        let old = self.saved
        if steps != old.pillars.dailyStepGoal {
            next.steps = steps
        }
        if workouts != old.pillars.weeklyWorkoutTarget {
            next.workouts = workouts
        }
        if checkIns != old.pillars.weeklyCheckInTarget {
            next.checkIns = checkIns
        }
        if sleepHours != old.pillars.sleepHoursGoal {
            next.sleepHours = sleepHours
        }
        if result != old.result {
            next.result = result
        }
        if food != old.food {
            next.food = food
        }
        self = next
    }

    public mutating func choose(_ measure: BodyGoal.Measure?) {
        guard let measure, let body, let value = body.value(measure) else {
            result = nil
            // Food worked out for a change would keep the change going, so it goes back to holding.
            food = body
                .flatMap { saved.result == nil ? nil : withSavedRest(GoalPlan.food(for: nil, body: $0)) }
                ?? saved.food
            return
        }
        set(measure, target: value, pace: 0, current: value)
    }

    /// Stays at today's value, for a goal that is reached.
    public mutating func hold() {
        guard let result, let current else { return }
        set(result.measure, target: current, pace: 0, current: current)
    }

    /// To the next half kilogram or centimetre, so targets are round numbers.
    public mutating func stepTarget(up: Bool) {
        guard let target = result?.target else { return }
        let halves = target * 2
        setTarget((up ? (halves + 0.01).rounded(.up) : (halves - 0.01).rounded(.down)) / 2)
    }

    private mutating func setTarget(_ target: Double) {
        guard let body, let result, let current else { return }
        let range = GoalPlan.targetRange(result.measure, body: body)
        // Someone already below the lowest healthy weight can go up, and down no further than today.
        let bounded = min(max(target, min(range.lowerBound, current)), range.upperBound)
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
            food = withSavedRest(GoalPlan.food(for: goal, body: body))
        } catch {
            result = saved.result
        }
    }

    /// Carbs and fat are only ever set by hand, so they stay.
    private func withSavedRest(_ plan: NutritionDailyTarget) -> NutritionDailyTarget {
        NutritionDailyTarget(
            caloriesKcal: plan.caloriesKcal,
            proteinGrams: plan.proteinGrams,
            carbsGrams: saved.food?.carbsGrams,
            fatGrams: saved.food?.fatGrams
        )
    }

    /// What food would be if it were worked out again today. Nil when it would not really change, or when a
    /// guess is all there is to go on.
    public var correctedFood: NutritionDailyTarget? {
        guard let body, let result, body.measuredKcal != nil || hasArrived || isTooFast else { return nil }
        let plan = GoalPlan.food(for: result, body: body)
        guard let food, abs(plan.caloriesKcal - food.caloriesKcal) >= 100 else { return nil }
        return withSavedRest(plan)
    }

    public mutating func useCorrectedFood() {
        food = correctedFood ?? food
    }
}
