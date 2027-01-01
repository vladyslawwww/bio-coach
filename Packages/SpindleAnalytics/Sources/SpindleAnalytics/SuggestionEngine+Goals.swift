import SpindleDomain

/// What a goal needs, and goals that are far from what really happens.
extension SuggestionEngine {
    static func needed(_ context: Context) -> [Suggestion] {
        var found: [Suggestion] = []
        func add(_ kind: RoutineItemKind, _ title: String, _ reason: String) {
            guard let item = context.config.item(kind: kind), !item.isEnabled else { return }
            found.append(Suggestion(
                from: .place(kind, nil),
                to: .place(kind, item.slot),
                title: title,
                reason: reason,
                pillar: .food,
                isNeeded: true
            ))
        }
        let planned = context.input.measurements.schedule?.cadenceDays
        let days = planned ?? context.config.measurementCadenceDays
        switch context.goals.result?.measure {
        case .weight: add(.weighIn, "Weigh in as part of your day", "Your goal is a weight.")
        case .waist: add(
                .bodyMeasurements,
                "Measure your waist every \(days) days",
                "Your goal is a waist size."
            )
        case nil:
            if planned != nil {
                add(
                    .bodyMeasurements,
                    "Put measuring on your list",
                    "You plan to measure every \(days) days."
                )
            }
        }
        return food(context) + found
    }

    private static func food(_ context: Context) -> [Suggestion] {
        let body = GoalPlan.Body(input: context.input)
        let draft = GoalDraft(saved: context.goals, body: body, now: context.input.referenceDate)
        guard let old = context.goals.food, let new = draft.correctedFood else { return [] }
        let reason = body?.measuredKcal
            .map { "Your logs show you use about \((Int($0 / 50) * 50).formatted()) kcal a day." }
            ?? "Your food goal no longer fits your weight."
        return [Suggestion(
            from: .food(old),
            to: .food(new),
            title: "Aim for \(new.caloriesKcal.formatted()) kcal a day",
            reason: "\(reason) The goal is \(old.caloriesKcal.formatted()).",
            pillar: .food,
            // A new estimate can wait for the last change to settle. A goal that is reached or unsafe cannot.
            isNeeded: draft.hasArrived || draft.isTooFast
        )]
    }

    static func goalChanges(_ context: Context) -> [Suggestion] {
        let calendar = context.input.calendar
        let wasPaused = (0 ..< 5 * 7).contains { offset in
            calendar.date(byAdding: .day, value: -offset, to: context.input.referenceDate)
                .flatMap { context.input.wellnessSnapshot.pause(on: $0, calendar: calendar) } != nil
        }
        // Time off says nothing about what is realistic.
        guard !wasPaused else { return [] }
        let baseline = GoalBaseline(input: context.input)
        let goals = context.goals.pillars
        return [
            steps(goals.dailyStepGoal, baseline),
            weekly(
                baseline.trainingDays, goal: goals.weeklyWorkoutTarget, allowed: 2 ... 5, .strength
            ),
            weekly(baseline.checkInDays, goal: goals.weeklyCheckInTarget, allowed: 1 ... 7, .mind),
        ].compactMap(\.self)
    }

    private static func steps(_ goal: Int, _ baseline: GoalBaseline) -> Suggestion? {
        guard let average = baseline.averageSteps, baseline.stepDays >= enoughDays else { return nil }
        let value: Int
        if Double(average) < Double(goal) * 0.7 {
            value = GoalBaseline.closerSteps(from: average)
        } else if Double(average) >= Double(goal) * 1.2 {
            // Past this, more steps add little.
            value = min(10000, average / 500 * 500)
        } else {
            return nil
        }
        guard average < goal ? value < goal : value > goal else { return nil }
        return Suggestion(
            from: .steps(goal),
            to: .steps(value),
            title: "Aim for \(value.formatted()) steps a day",
            reason: "You average \(average.formatted()). Your goal is \(goal.formatted()).",
            pillar: .movement
        )
    }

    private static func weekly(
        _ weeks: [Int], goal: Int, allowed: ClosedRange<Int>, _ pillar: PillarKind
    ) -> Suggestion? {
        // Weeks from before someone started would make every goal look too high.
        guard weeks.count(where: { $0 > 0 }) >= 3, let best = weeks.max(), let least = weeks.min()
        else { return nil }
        let value: Int
        let reason: String
        if best < goal {
            value = max(best, allowed.lowerBound)
            reason = "Your best of the last \(weeks.count) weeks was \(best). Your goal is \(goal)."
        } else if least > goal {
            value = min(least, allowed.upperBound)
            reason = "You did at least \(least) in each of the last \(weeks.count) weeks."
        } else {
            return nil
        }
        guard best < goal ? value < goal : value > goal else { return nil }
        let isTraining = pillar == .strength
        let noun = isTraining ? "workout" : "check-in"
        return Suggestion(
            from: isTraining ? .workouts(goal) : .checkIns(goal),
            to: isTraining ? .workouts(value) : .checkIns(value),
            title: "Aim for \(value) \(noun)\(value == 1 ? "" : "s") a week",
            reason: reason,
            pillar: pillar
        )
    }
}
