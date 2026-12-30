import BioCoachDomain
import Foundation
import Testing

// WHITEBOX: Verifies StrengthTrend multi-exercise 1RM averaging directly without duplicating correlation fixtures.
@testable import BioCoachAnalytics

@Suite("Strength trend averaging")
struct StrengthTrendTests {
    private let dayOne = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Averages relative 1RM changes across multiple exercises in one session")
    func averagesRelativeChangesAcrossMultipleExercises() throws {
        let dayTwo = dayOne.addingTimeInterval(86400)
        let snap1 = try makeSnapshot(id: "2025-12-06", date: dayOne, bench: 100, squat: 100)
        let snap2 = try makeSnapshot(id: "2025-12-07", date: dayTwo, bench: 110, squat: 110)

        let changes = StrengthTrend.changes(in: [snap1, snap2])
        let delta = try #require(changes["2025-12-07"])
        #expect(abs(delta - 0.10) < 0.0001)
    }

    @Test("An unloaded set does not lower a previously recorded strength estimate")
    func unloadedSetsDoNotResetStrengthHistory() throws {
        let dayTwo = dayOne.addingTimeInterval(86400)
        let dayThree = dayTwo.addingTimeInterval(86400)
        let first = try makeSnapshot(id: "first", date: dayOne, bench: 100, squat: 100)
        let unloaded = try makeSnapshot(id: "unloaded", date: dayTwo, bench: 0, squat: 0)
        let heavier = try makeSnapshot(id: "heavier", date: dayThree, bench: 110, squat: 110)

        let changes = StrengthTrend.changes(in: [first, unloaded, heavier])

        #expect(changes["unloaded"] == nil)
        let delta = try #require(changes["heavier"])
        #expect(abs(delta - 0.10) < 0.0001)
    }

    private func makeSnapshot(
        id: String,
        date: Date,
        bench: Double,
        squat: Double
    ) throws -> DailyHealthSnapshot {
        let session = try WorkoutSession(
            startedAt: date,
            durationMinutes: 40,
            sets: [
                ExerciseSetLog(
                    exerciseName: "Bench Press",
                    loadKg: bench,
                    reps: 1,
                    rir: 2,
                    mindMuscleConnection: 4,
                    perceivedTension: 4
                ),
                ExerciseSetLog(
                    exerciseName: "Squat",
                    loadKg: squat,
                    reps: 1,
                    rir: 2,
                    mindMuscleConnection: 4,
                    perceivedTension: 4
                ),
            ]
        )
        return DailyHealthSnapshot(id: id, day: date, steps: 0, activeEnergyKcal: 0, workouts: [session])
    }
}
