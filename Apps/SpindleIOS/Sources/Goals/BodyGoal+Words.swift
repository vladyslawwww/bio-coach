import SpindleAnalytics
import SpindleDomain

extension BodyGoal.Measure {
    var title: String {
        switch self {
        case .weight: "Weight"
        case .waist: "Waist"
        }
    }

    func text(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0 ... 2)))) \(kind.unit)"
    }
}

extension BodyGoal {
    var summary: String {
        pacePerWeek == 0 ? "Hold \(measure.text(target))"
            : "\(measure.text(target)), \(measure.text(pacePerWeek)) a week"
    }
}

extension GoalPlan.Limit {
    /// Why the pace stops here.
    var reason: String {
        switch self {
        case .muscle: "It stops here. Losing more than 1% of your weight a week tends to cost muscle."
        case .fatGain: "It stops here. Gaining faster would mostly add fat."
        case .food: "It stops here. Going faster would mean eating under "
            + "\(Int(GoalPlan.minimumKcal).formatted()) kcal a day."
        case .underweight: "Your weight is at the low end for your height, so losing is not on offer."
        }
    }
}

extension GoalDraft {
    /// What to know about the result as it stands, in a sentence or two.
    var comment: String {
        guard let result, let body else { return "" }
        if hasArrived {
            return "Pick the next target, or hold it here."
        }
        guard let fastest else { return holdComment(body) }
        if isTooFast {
            return "That pace was set at a higher weight. Now \(result.measure.text(fastest.pace)) a week is "
                + "the limit, so your food follows that."
        }
        if result.pacePerWeek >= fastest.pace - 0.001 {
            return fastest.limit.reason
        }
        if GoalPlan.lowestTarget(result.measure, body: body) == result.target {
            return "The target stops here. Lower is underweight for your height."
        }
        guard result.changePerWeek < 0 else {
            return "Reasonable. Slow enough to be mostly muscle if you train."
        }
        return body.heightCm == nil
            ? "Slow enough to keep your muscle. Add your height, and the target is checked against it too."
            : "Reasonable. Slow enough to keep your muscle."
    }

    private func holdComment(_ body: GoalPlan.Body) -> String {
        let losing = GoalPlan.fastestPace(losing: true, body: body)
        if losing.pace < GoalPlan.paceStep {
            return losing.limit == .food
                ? "Losing would mean eating under \(Int(GoalPlan.minimumKcal).formatted()) kcal a day, "
                + "so it is not on offer."
                : losing.limit.reason
        }
        return "No end date, because there is nothing to reach. Move the target to change that."
    }
}
