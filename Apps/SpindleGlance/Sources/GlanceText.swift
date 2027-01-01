import Foundation
import SpindleDomain

/// The same words on every surface.
extension TodayGlance {
    func moment(at date: Date) -> String {
        slotStarts.last { $0.date <= date }?.slot.moment ?? "today"
    }

    func headline(at date: Date) -> String {
        if isPaused {
            return "Your routine is paused"
        }
        if isCovered {
            return "Today is covered"
        }
        let count = steps(at: date).count
        return switch count {
        case 0: "Nothing left \(moment(at: date))"
        case 1: "One thing left \(moment(at: date))"
        default: "\(count) left \(moment(at: date))"
        }
    }

    var goalText: String {
        "\(goalsMet) of \(goals.count) goals met"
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
