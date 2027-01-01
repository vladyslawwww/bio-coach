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

extension RoutineItemKind {
    /// Names what the button does.
    var actionTitle: String {
        switch self {
        case .weighIn: "Weigh in"
        case .bodyMeasurements: "Take measurements"
        case .moodEnergyCheckIn: "Check in"
        case .morningSupplements: "Take morning stack"
        case .caffeineLog: "Log coffee"
        case .hydrationTarget: "Log one bottle"
        case .workoutOrMVS: "Start training"
        case .eveningSupplements: "Take evening stack"
        case .eveningCloseout: "Close the day"
        }
    }
}
