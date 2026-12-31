import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Exercise progress analytics, PRs, and daily log lookup")
struct ExerciseProgressAnalyticsTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private let dayOne = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Detects Weight, Est. 1RM, and Volume PRs while excluding warmup sets")
    func detectsPRsAndIgnoresWarmups() throws {
        let s1Set = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let session1 = WorkoutSession(startedAt: dayOne, durationMinutes: 40, sets: [s1Set])

        let warmup = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 90,
            reps: 5,
            rir: 4,
            mindMuscleConnection: 3,
            perceivedTension: 3,
            isWarmup: true
        )
        let heavier = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 85,
            reps: 8,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 5
        )
        let lighter = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 75,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )

        #expect(ExerciseProgressAnalytics.prBadges(for: warmup, in: [session1]).isEmpty)
        let badges = ExerciseProgressAnalytics.prBadges(for: heavier, in: [session1])
        #expect(badges.contains(.maxWeight))
        #expect(badges.contains(.estimatedOneRepMax))
        #expect(badges.contains(.maxSetVolume))
        #expect(ExerciseProgressAnalytics.prBadges(for: lighter, in: [session1]).isEmpty)
    }

    @Test("A session starting exactly at the cutoff does not suppress a personal record")
    func cutoffSessionIsNotPriorHistory() throws {
        let set = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let session = WorkoutSession(startedAt: dayOne, durationMinutes: 40, sets: [set])
        let atCutoff = ExerciseProgressAnalytics.prBadges(for: set, in: [session], priorTo: dayOne)
        let afterCutoff = ExerciseProgressAnalytics.prBadges(
            for: set, in: [session], priorTo: dayOne.addingTimeInterval(1)
        )
        #expect(atCutoff != afterCutoff)
        #expect(afterCutoff.isEmpty)
    }

    @Test("Computes chronological history, last session reference, all-time PRs, and logged days")
    func historyLastSessionAndDailyLookup() throws {
        let dayTwo = dayOne.addingTimeInterval(86400 * 3)
        let firstSet = try ExerciseSetLog(
            exerciseName: "Barbell Back Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let secondSet = try ExerciseSetLog(
            exerciseName: "Barbell Back Squat",
            loadKg: 105,
            reps: 5,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 5
        )
        let s1 = WorkoutSession(startedAt: dayOne, durationMinutes: 45, sets: [firstSet])
        let s2 = WorkoutSession(startedAt: dayTwo, durationMinutes: 50, sets: [secondSet])

        let history = ExerciseProgressAnalytics.history(forExerciseName: "Barbell Back Squat", in: [s2, s1])
        #expect(history.map(\.bestWeightKg) == [100, 105])

        let lastBeforeDayTwo = ExerciseProgressAnalytics.lastSession(
            forExerciseName: "Barbell Back Squat",
            before: dayTwo,
            in: [s1, s2]
        )
        #expect(lastBeforeDayTwo?.bestWeightKg == 100)

        let prs = ExerciseProgressAnalytics.personalRecords(
            forExerciseName: "Barbell Back Squat",
            in: [s1, s2]
        )
        #expect(prs.maxWeightKg == 105)
        #expect(prs.maxWeightReps == 5)
        #expect(prs.sessionCount == 2)
        #expect(prs.totalWorkingSets == 2)

        let dayOneSessions = ExerciseProgressAnalytics.sessions(on: dayOne, in: [s1, s2], calendar: utc)
        #expect(dayOneSessions.map(\.id) == [s1.id])
        #expect(ExerciseProgressAnalytics.loggedDayIDs(in: [s1, s2], calendar: utc).count == 2)
    }

    @Test("Set volume at exact prior tolerance boundary does not trigger a Volume PR")
    func exactVolumeToleranceBoundaryIsNotPR() throws {
        let priorSet = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let session = WorkoutSession(startedAt: dayOne, durationMinutes: 30, sets: [priorSet])
        let boundarySet = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 64.005,
            reps: 10,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let badges = ExerciseProgressAnalytics.prBadges(for: boundarySet, in: [session])
        #expect(!badges.contains(.maxSetVolume))

        let oneRepBase = try ExerciseSetLog(
            exerciseName: "Overhead Press",
            loadKg: 100,
            reps: 1,
            rir: 0,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let oneRepBoundary = try ExerciseSetLog(
            exerciseName: "Overhead Press",
            loadKg: 100.05,
            reps: 1,
            rir: 0,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let ohpSession = WorkoutSession(startedAt: dayOne, durationMinutes: 20, sets: [oneRepBase])
        let ohpBadges = ExerciseProgressAnalytics.prBadges(for: oneRepBoundary, in: [ohpSession])
        #expect(!ohpBadges.contains(.estimatedOneRepMax))
    }

    @Test("Same-session equal second set does not earn duplicate PR badges")
    func sameSessionEqualSetDoesNotDuplicatePR() throws {
        let first = try makePressSet(loadKg: 22, rir: 1)
        let equalSecond = try makePressSet(loadKg: 22, rir: 0)
        let heavierThird = try makePressSet(loadKg: 24, rir: 0)
        let session = WorkoutSession(
            startedAt: dayOne,
            durationMinutes: 35,
            sets: [first, equalSecond, heavierThird]
        )
        let firstBadges = ExerciseProgressAnalytics.prBadges(
            for: first,
            in: [session],
            excludingSessionID: session.id,
            priorSameSessionSets: []
        )
        let secondBadges = ExerciseProgressAnalytics.prBadges(
            for: equalSecond,
            in: [session],
            excludingSessionID: session.id,
            priorSameSessionSets: [first]
        )
        let thirdBadges = ExerciseProgressAnalytics.prBadges(
            for: heavierThird,
            in: [session],
            excludingSessionID: session.id,
            priorSameSessionSets: [first, equalSecond]
        )
        #expect(firstBadges == [.maxWeight])
        #expect(secondBadges.isEmpty)
        #expect(thirdBadges.contains(.maxWeight))
    }

    @Test("An unloaded first set does not establish a weight record")
    func unloadedSetDoesNotEstablishPR() throws {
        let set = try makePressSet(loadKg: 0, rir: 2)
        #expect(ExerciseProgressAnalytics.prBadges(for: set, in: []).isEmpty)
    }

    private func makePressSet(loadKg: Double, rir: Int) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: "Incline Dumbbell Press",
            loadKg: loadKg,
            reps: 10,
            rir: rir,
            mindMuscleConnection: 4,
            perceivedTension: 5
        )
    }

    @Test("Clamps extreme finite load volume and 1RM to finite numbers without trapping")
    func clampsExtremeFiniteSetMetrics() throws {
        let extreme = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 1e308,
            reps: 8,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        #expect(extreme.setVolumeKg.isFinite)
        #expect(extreme.estimatedOneRepMaxKg.isFinite)
    }

    @Test("Matches sets by catalog ID across aliases and rejects distinct catalog IDs")
    func matchesByCatalogIDWithoutFalsePositives() throws {
        let bench = try ExerciseSetLog(
            exerciseName: "Flat Press Alias",
            exerciseID: "barbell_bench_press",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        #expect(ExerciseProgressAnalytics.matches(
            set: bench,
            exerciseName: "Barbell Bench Press",
            exerciseID: "barbell_bench_press"
        ))
        #expect(!ExerciseProgressAnalytics.matches(
            set: bench,
            exerciseName: "Barbell Squat",
            exerciseID: "barbell_squat"
        ))
    }
}
