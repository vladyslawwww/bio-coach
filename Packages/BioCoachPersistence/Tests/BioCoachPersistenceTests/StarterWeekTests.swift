import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Starter week")
struct StarterWeekTests {
    @Test("AC-1 creates a starter week from intake answers")
    func createsProfileSpecificWeek() throws {
        let first = try StarterWeekGenerator().generate(answers: answers(
            goals: "Build strength",
            schedule: "Two days: Monday and Thursday",
            equipment: "Dumbbells at home",
            constraints: "Keep sessions brief"
        ))
        let second = try StarterWeekGenerator().generate(answers: answers(
            goals: "Improve conditioning",
            schedule: "One day on Saturday",
            equipment: "Bodyweight only",
            constraints: "No jumping"
        ))

        #expect(first.label == "Starter week")
        #expect(first.sessions.count == 2)
        #expect(first.sessions.first?.dayLabel == "Monday")
        #expect(second.sessions.count == 1)
        #expect(first.sessions.first?.exerciseName != second.sessions.first?.exerciseName)
    }

    @Test("AC-1 restores the exact saved week after recreating the store")
    func restoresSavedWeek() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let file = directory.appending(path: "starter-week.json")
        let week = try StarterWeekGenerator().generate(answers: answers(
            goals: "Build strength",
            schedule: "Tuesday and Friday",
            equipment: "Resistance bands",
            constraints: "Brief sessions"
        ))
        try await FileStarterWeekRepository(file: file).save(week, profileID: "synthetic-a")

        let restored = try await FileStarterWeekRepository(file: file).load(profileID: "synthetic-a")

        #expect(restored == week)
        try FileManager.default.removeItem(at: directory)
    }

    @Test("Duration minutes in schedule text are not parsed as weekly session count")
    func ignoresDurationMinutesWhenCountingSessions() throws {
        let shortSessions = try StarterWeekGenerator().generate(answers: answers(
            goals: "Energy & consistency",
            schedule: "Short 20-min sessions",
            equipment: "Dumbbells at home",
            constraints: "Busy workdays"
        ))
        let decimalHours = try StarterWeekGenerator().generate(answers: answers(
            goals: "Build strength",
            schedule: "1.5 hours, 3 days per week",
            equipment: "Commercial gym",
            constraints: "Busy workdays"
        ))
        let minuteRange = try StarterWeekGenerator().generate(answers: answers(
            goals: "Build strength",
            schedule: "45\u{2013}60 minutes, 3 days per week",
            equipment: "Commercial gym",
            constraints: "Busy workdays"
        ))

        #expect(shortSessions.sessions.count == 2)
        #expect(decimalHours.sessions.count == 3)
        #expect(minuteRange.sessions.count == 3)
    }

    private func answers(
        goals: String,
        schedule: String,
        equipment: String,
        constraints: String
    ) -> [IntakeQuestion: String] {
        [
            .goals: goals,
            .schedule: schedule,
            .equipment: equipment,
            .constraints: constraints,
            .currentTraining: "Returning after a break",
            .eatingHabits: "Regular meals",
            .sleep: "Variable",
            .supplements: "None",
            .recurringObstacles: "Getting started",
        ]
    }
}
