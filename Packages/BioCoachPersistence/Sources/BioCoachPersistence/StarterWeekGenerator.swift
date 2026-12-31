import BioCoachDomain
import Foundation

public struct StarterWeekGenerator: Sendable {
    public init() {}

    public func generate(answers: [IntakeQuestion: String]) throws -> StarterWeek {
        let required = IntakeQuestion.allCases.filter { !$0.isOptionalProfileQuestion }
        guard required.allSatisfy({
            !(answers[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else {
            throw IntakeDraftStoreError.incompleteAnswers
        }

        let schedule = normalized(answers[.schedule] ?? "")
        let days = scheduledDays(in: schedule)
        let desiredCount = sessionCount(in: schedule)
        let count = min(max(days.isEmpty ? desiredCount : min(days.count, desiredCount), 1), 4)
        let sessionDays = Array((days + defaultDays).prefix(count))
        let equipment = normalized(answers[.equipment] ?? "")
        let goal = normalized(answers[.goals] ?? "")
        let constraint = normalized(answers[.constraints] ?? "")
        let exercises = exerciseChoices(equipment: equipment, goal: goal, constraint: constraint)

        let sessions = sessionDays.enumerated().map { index, day in
            let exercise = exercises[index % exercises.count]
            return StarterWeekSession(
                id: index,
                dayLabel: day,
                focus: index.isMultiple(of: 2) ? "Full body · strength" : "Full body · practice",
                exerciseName: exercise,
                target: TrainingSetTarget(loadKg: nil, reps: 8, sets: 2)
            )
        }
        return StarterWeek(sessions: sessions)
    }

    private var defaultDays: [String] {
        ["Monday", "Thursday", "Saturday", "Tuesday"]
    }

    private func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }

    private func scheduledDays(in schedule: String) -> [String] {
        let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        return weekdays.filter { schedule.contains($0.lowercased()) }
    }

    private func sessionCount(in schedule: String) -> Int {
        if let explicit = explicitDayCount(in: schedule) {
            return min(max(explicit, 1), 4)
        }
        let strippedDurations = schedule.replacingOccurrences(
            of: #"\b\d+(?:[.,]\d+)?(?:\s*[-–—]\s*\d+(?:[.,]\d+)?)?\s*-?\s*(?:min(?:ute)?s?|hr|hour(?:s)?)\b"#,
            with: "",
            options: .regularExpression
        )
        let digits = strippedDurations.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first
        if let digits {
            return min(max(digits, 1), 4)
        }
        if schedule.contains("four") {
            return 4
        }
        if schedule.contains("three") {
            return 3
        }
        if schedule.contains("two") || schedule.contains("twice") {
            return 2
        }
        if schedule.contains("once") || schedule.contains("one day") {
            return 1
        }
        return 2
    }

    private func explicitDayCount(in schedule: String) -> Int? {
        let pattern = #"\b(\d+)\s*(?:days?|sessions?|workouts?|times?|x)\b"#
        guard
            let regex = try? // Static regex literal verified by unit tests.
            NSRegularExpression(pattern: pattern),
            let match = regex.firstMatch(
                in: schedule,
                range: NSRange(schedule.startIndex..., in: schedule)
            ),
            let range = Range(match.range(at: 1), in: schedule)
        else {
            return nil
        }
        return Int(schedule[range])
    }

    private func exerciseChoices(equipment: String, goal: String, constraint: String) -> [String] {
        let noImpact = constraint.contains("no jump") || constraint.contains("impact")
        if equipment.contains("dumbbell") || equipment.contains("kettlebell") {
            return goal.contains("strength") ? ["Goblet Squat", "Dumbbell Row"] : [
                "Dumbbell Squat",
                "Dumbbell Row",
            ]
        }
        if equipment.contains("band") {
            return ["Band Squat", "Band Row"]
        }
        if equipment.contains("machine") || equipment.contains("gym") {
            return ["Leg Press", "Seated Row"]
        }
        return noImpact ? ["Bodyweight Squat", "Wall Push-Up"] : ["Bodyweight Squat", "Incline Push-Up"]
    }
}
