public import SpindleDomain

/// What the edited goals say, and what gets saved.
public extension GoalDraft {
    /// Where the measure stands today.
    var current: Double? {
        result.flatMap { body?.value($0.measure) }
    }

    var hasArrived: Bool {
        guard let result, let current else { return false }
        return result.hasArrived(at: current)
    }

    /// Nil when there is no pace to choose: nothing to reach, or already there.
    var fastest: (pace: Double, limit: GoalPlan.Limit)? {
        guard let body, let result, result.pacePerWeek > 0, !hasArrived else { return nil }
        return GoalPlan.fastestPace(losing: result.changePerWeek < 0, body: body)
    }

    /// Whether the body changed so much that the saved pace is now too fast for it.
    var isTooFast: Bool {
        guard let result, let fastest else { return false }
        return result.pacePerWeek > fastest.pace + 0.001
    }

    func settings() throws -> GoalSettings {
        try GoalSettings(result: result, pillars: pillars(), food: food)
    }

    func pillars() throws -> PillarGoalThresholds {
        try PillarGoalThresholds(
            dailyStepGoal: steps,
            sleepHoursGoal: sleepHours,
            proteinTargetRatio: saved.pillars.proteinTargetRatio,
            hydrationTargetRatio: saved.pillars.hydrationTargetRatio,
            weeklyWorkoutTarget: workouts,
            weeklyCheckInTarget: checkIns
        )
    }

    var isChanged: Bool {
        result != saved.result || food != saved.food || steps != saved.pillars.dailyStepGoal
            || workouts != saved.pillars.weeklyWorkoutTarget || checkIns != saved.pillars.weeklyCheckInTarget
            || sleepHours != saved.pillars.sleepHoursGoal
    }
}
