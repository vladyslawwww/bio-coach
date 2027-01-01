import Foundation
import SpindleDomain

/// Reads one pillar's own measure out of the logs.
struct StrandSource {
    let pillar: PillarKind
    let input: HistoricalAnalytics3DEngine.Input
    let thresholds: PillarGoalThresholds

    var measure: String {
        switch pillar {
        case .food: "Protein"
        case .movement: "Steps"
        case .strength: "Working sets"
        case .mind: "Energy, of 5"
        case .sleep: "Sleep"
        }
    }

    var unit: String {
        switch pillar {
        case .food: "g"
        case .movement: "steps"
        case .strength: "sets"
        case .mind: ""
        case .sleep: "h"
        }
    }

    var noun: String {
        switch pillar {
        case .strength: "session"
        case .sleep: "night"
        case .mind: "check-in"
        default: "day"
        }
    }

    var goal: Double? {
        switch pillar {
        case .food:
            input.healthSnapshots.last { $0.nutrition != nil }?.nutrition
                .map { $0.targetProteinGrams * thresholds.proteinTargetRatio }
                .flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        case .movement: Double(thresholds.dailyStepGoal)
        case .sleep: thresholds.sleepHoursGoal
        case .strength, .mind: nil
        }
    }

    private var days: [Date] {
        let today = input.calendar.startOfDay(for: input.referenceDate)
        return (0 ..< PillarStrand.windowDays).reversed().compactMap {
            input.calendar.date(byAdding: .day, value: -$0, to: today)
        }
    }

    func samples() -> [PillarStrand.Sample] {
        let index = PillarCalendarDataIndex(input: input)
        let today = input.calendar.startOfDay(for: input.referenceDate)
        return days.compactMap { day in
            let dayID = DailyHealthSnapshot.dayIdentifier(for: day, calendar: input.calendar)
            guard let value = value(dayID: dayID, index: index), value.isFinite, value > 0 else { return nil }
            // Food and steps keep growing through the day.
            let grows = pillar == .food || pillar == .movement
            return .init(day: day, value: value, isPartial: grows && day == today)
        }
    }

    private func value(dayID: String, index: PillarCalendarDataIndex) -> Double? {
        let snapshot = index.snapshotsByDayID[dayID]
        switch pillar {
        case .food: return snapshot?.nutrition?.proteinGrams
        case .movement: return snapshot?.measuredSteps.map(Double.init)
        case .strength: return index.workingSetsByDayID[dayID].map(Double.init)
        case .mind: return snapshot?.mood.map { Double($0.energyScore) }
        case .sleep: return snapshot?.sleep?.durationHours
        }
    }
}
