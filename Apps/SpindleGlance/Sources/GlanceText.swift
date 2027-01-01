import SpindleDomain

/// The same words on every surface.
extension TodayGlance {
    var goalText: String {
        "\(goalsMet) of \(goalsInUse) goals met"
    }
}

extension TodayGlance.Water {
    var amountText: String {
        "\(loggedMillilitres.formatted()) of \(routine.dailyGoalMillilitres.formatted()) mL"
    }

    var leftText: String {
        switch bottlesLeft {
        case 0: "Water goal met"
        case 1: "One bottle left"
        default: "\(bottlesLeft) bottles left"
        }
    }
}
