import BioCoachDomain
import Foundation

/// The answer to "How do you know?".
extension StrandSource {
    /// What meets the goal on the day screen, matching `PillarCalendarEngine`.
    private var rule: String {
        switch pillar {
        case .physique:
            "Protein at \(Int((thresholds.proteinTargetRatio * 100).rounded()))% of your target"
        case .longevity:
            "\(thresholds.dailyStepGoal.formatted()) steps and "
                + "\(thresholds.sleepHoursGoal.formatted()) h of sleep"
        case .strength:
            "A session, or a rest day after \(thresholds.weeklyWorkoutTarget) this week"
        case .consistency: "Any two habits in a day"
        case .readiness: "A check-in. Sleep or heart data fills half"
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
        case .physique:
            input.healthSnapshots.last { $0.nutrition != nil }?.nutrition?.source.plainName ?? "None yet"
        case .longevity, .readiness: "Apple Health"
        case .strength: "Sets you logged"
        case .consistency: "Everything you log"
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
