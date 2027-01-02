import Foundation
import SpindleDomain
import Testing

// WHITEBOX: Verifies StrengthTrend multi-exercise 1RM averaging directly without duplicating correlation fixtures.
@testable import SpindleAnalytics

@Suite("Strength trend averaging")
struct StrengthTrendTests {
    private let dayOne = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Averages relative 1RM changes across multiple exercises in one session")
    func averagesRelativeChangesAcrossMultipleExercises() throws {
        let dayTwo = dayOne.addingTimeInterval(86400)
        let snap1 = try makeSessions(date: dayOne, bench: 100, squat: 100)
        let snap2 = try makeSessions(date: dayTwo, bench: 110, squat: 110)

        let changes = StrengthTrend.changes(in: [1: snap1, 2: snap2])
        let delta = try #require(changes[2])
        #expect(abs(delta - 0.10) < 0.0001)
    }

    @Test("An unloaded set does not lower a previously recorded strength estimate")
    func unloadedSetsDoNotResetStrengthHistory() throws {
        let dayTwo = dayOne.addingTimeInterval(86400)
        let dayThree = dayTwo.addingTimeInterval(86400)
        let first = try makeSessions(date: dayOne, bench: 100, squat: 100)
        let unloaded = try makeSessions(date: dayTwo, bench: 0, squat: 0)
        let heavier = try makeSessions(date: dayThree, bench: 110, squat: 110)

        let changes = StrengthTrend.changes(in: [1: first, 2: unloaded, 9: heavier])

        #expect(changes[2] == nil)
        let delta = try #require(changes[9])
        #expect(abs(delta - 0.10) < 0.0001)
    }

    private func makeSessions(
        date: Date,
        bench: Double,
        squat: Double
    ) throws -> [WorkoutSession] {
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
        return [session]
    }
}
