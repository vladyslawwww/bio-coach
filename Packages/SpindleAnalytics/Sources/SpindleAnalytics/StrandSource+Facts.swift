import Foundation
import SpindleDomain

/// The answer to "How do you know?".
extension StrandSource {
    /// What meets the goal on the day screen, matching `PillarCalendarEngine`.
    private var rule: String {
        switch pillar {
        case .food:
            "Protein, calories and water are near your targets. Only what you log counts"
        case .movement:
            "\(thresholds.dailyStepGoal.formatted()) steps, "
                + "or \(PillarGoalThresholds.dailyCardioMinutes) minutes of cardio"
        case .strength:
            "A session of \(PillarGoalThresholds.minimumStrengthWorkingSets) sets or more, a day after one, "
                + "or \(thresholds.weeklyWorkoutTarget) sessions this week"
        case .mind: "You check in, or already did \(thresholds.weeklyCheckInTarget) times this week. "
            + "How you feel never lowers it"
        case .sleep:
            "\(thresholds.sleepHoursGoal.formatted()) h, and bed within an hour of your usual"
        }
    }

    func facts(samples: [PillarStrand.Sample]) -> [PillarStrand.Fact] {
        let windowDays = PillarStrand.windowDays
        var facts: [PillarStrand.Fact] = [.init(label: "Goal met when", value: rule)]
        if let latest = samples.last {
            let day = latest.day.formatted(
                Date.FormatStyle(calendar: input.calendar, timeZone: input.calendar.timeZone)
                    .weekday(.abbreviated).day().month(.abbreviated)
            )
            facts.append(.init(
                label: "Latest",
                value: "\(ChartTakeaway.reading(latest.value, unit: unit)), \(day)"
            ))
        }
        facts.append(.init(label: "Based on", value: "\(samples.count) of the last \(windowDays) days"))
        if pillar != .strength, samples.count < windowDays {
            facts.append(.init(label: "Missing", value: "\(windowDays - samples.count) days, left out"))
        }
        facts.append(.init(label: "Source", value: sourceName))
        return facts
    }

    private var sourceName: String {
        switch pillar {
        case .food:
            input.healthSnapshots.last { $0.nutrition != nil }?.nutrition?.source.plainName ?? "None yet"
        case .movement, .sleep: "Apple Health"
        case .strength: "Sets you logged"
        case .mind: "Your check-ins"
        }
    }
}

extension DataSourceKind {
    var plainName: String {
        switch self {
        case .appleHealth: "Apple Health"
        case .appleWatch: "Apple Watch"
        case .fitatuViaHealthKit: "Fitatu, through Apple Health"
        case .fitatuImport: "Fitatu file"
        case .manualEntry: "Typed in by you"
        }
    }
}
