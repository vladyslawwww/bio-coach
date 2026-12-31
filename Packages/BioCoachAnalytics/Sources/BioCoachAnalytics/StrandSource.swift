import BioCoachDomain
import Foundation

/// Reads one pillar's own measure out of the logs.
struct StrandSource {
    let pillar: PillarKind
    let input: HistoricalAnalytics3DEngine.Input
    let thresholds: PillarGoalThresholds

    var measure: String {
        switch pillar {
        case .physique: "Protein"
        case .longevity: "Steps"
        case .strength: "Working sets"
        case .consistency: "Habits logged, of 7"
        case .readiness: "Sleep"
        }
    }

    var unit: String {
        switch pillar {
        case .physique: "g"
        case .longevity: "steps"
        case .strength: "sets"
        case .consistency: ""
        case .readiness: "h"
        }
    }

    var noun: String {
        switch pillar {
        case .strength: "session"
        case .readiness: "night"
        default: "day"
        }
    }

    var goal: Double? {
        switch pillar {
        case .physique:
            input.healthSnapshots.last { $0.nutrition != nil }?.nutrition
                .map { $0.targetProteinGrams * thresholds.proteinTargetRatio }
                .flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        case .longevity: Double(thresholds.dailyStepGoal)
        case .readiness: thresholds.sleepHoursGoal
        case .consistency: 2
        case .strength: nil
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
            // Sleep and finished sets do not keep growing through the day.
            let grows = pillar != .readiness && pillar != .strength
            return .init(day: day, value: value, isPartial: grows && day == today)
        }
    }

    private func value(dayID: String, index: PillarCalendarDataIndex) -> Double? {
        let snapshot = index.snapshotsByDayID[dayID]
        switch pillar {
        case .physique: return snapshot?.nutrition?.proteinGrams
        case .longevity: return snapshot?.measuredSteps.map(Double.init)
        case .strength: return index.workingSetsByDayID[dayID].map(Double.init)
        case .consistency:
            let habits = PillarCalendarEngine.habitMap(for: dayID, index: index, thresholds: thresholds)
            return Double(habits.values.count { $0 })
        case .readiness: return snapshot?.sleep?.durationHours
        }
    }
}
