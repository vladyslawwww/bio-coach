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
        }
    }
}
