import BioCoachDomain
import Foundation
import Testing

@Suite("Training progression boundaries and recovery")
struct TrainingProgressionBoundaryTests {
    func session(
        id: UUID = UUID(),
        day: TimeInterval,
        exercise: String = "Back Squat",
        loadKg: Double,
        reps: Int,
        rir: Int,
        setCount: Int = 1,
        isMVS: Bool = false
    ) throws -> WorkoutSession {
        let sets = try (0 ..< max(1, setCount)).map { _ in
            try ExerciseSetLog(
                exerciseName: exercise,
                loadKg: loadKg,
                reps: reps,
                rir: rir,
                mindMuscleConnection: 3,
                perceivedTension: 3
            )
        }
        return WorkoutSession(
            id: id,
            startedAt: Date(timeIntervalSince1970: day),
            durationMinutes: 45,
            sets: sets,
            isMinimumViableSession: isMVS
        )
    }

    @Test("AC-3: recovery triggers act independently and respect non-recovery boundaries")
    func recoveryTriggersIndependentAndBoundaryChecked() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 100, reps: 10, rir: 2, setCount: 3)]

        let severeSorenessOnly = TrainingProgressionEngine.recommend(
            history: history,
            feedback: TrainingRecoveryFeedback(soreness: 5, energy: 4)
        )
        #expect(severeSorenessOnly.action == .deload)
        #expect(severeSorenessOnly.target.loadKg == 90)
        #expect(severeSorenessOnly.target.sets == 2)

        let severeEnergyOnly = TrainingProgressionEngine.recommend(
            history: history,
            feedback: TrainingRecoveryFeedback(soreness: 2, energy: 1)
        )
        #expect(severeEnergyOnly.action == .deload)
        #expect(severeEnergyOnly.target.loadKg == 90)
        #expect(severeEnergyOnly.target.sets == 2)

        let mildSorenessOnly = TrainingProgressionEngine.recommend(
            history: history,
            feedback: TrainingRecoveryFeedback(soreness: 4, energy: 4)
        )
        #expect(mildSorenessOnly.action == .reduceVolume)
        #expect(mildSorenessOnly.target.loadKg == 100)
        #expect(mildSorenessOnly.target.sets == 2)

        let mildEnergyOnly = TrainingProgressionEngine.recommend(
            history: history,
            feedback: TrainingRecoveryFeedback(soreness: 2, energy: 2)
        )
        #expect(mildEnergyOnly.action == .reduceVolume)
        #expect(mildEnergyOnly.target.loadKg == 100)
        #expect(mildEnergyOnly.target.sets == 2)

        let normalBoundary = TrainingProgressionEngine.recommend(
            history: history,
            feedback: TrainingRecoveryFeedback(soreness: 3, energy: 3)
        )
        #expect(normalBoundary.action == .addReps)
        #expect(normalBoundary.target.loadKg == 100)
        #expect(normalBoundary.target.reps == 12)
        #expect(normalBoundary.target.sets == 3)
    }

    @Test("AC-3: recovery holds the one-set floor for mild and severe recovery on single-set sessions")
    func recoveryVolumeFloorHoldsOneSet() throws {
        let oneSetHistory = try [session(day: 1_760_000_000, loadKg: 100, reps: 10, rir: 2, setCount: 1)]
        let mildSoreness = TrainingProgressionEngine.recommend(
            history: oneSetHistory,
            feedback: TrainingRecoveryFeedback(soreness: 4, energy: 4)
        )
        let mildEnergy = TrainingProgressionEngine.recommend(
            history: oneSetHistory,
            feedback: TrainingRecoveryFeedback(soreness: 2, energy: 2)
        )
        let severeSoreness = TrainingProgressionEngine.recommend(
            history: oneSetHistory,
            feedback: TrainingRecoveryFeedback(soreness: 5, energy: 4)
        )
        let severeEnergy = TrainingProgressionEngine.recommend(
            history: oneSetHistory,
            feedback: TrainingRecoveryFeedback(soreness: 2, energy: 1)
        )

        #expect(mildSoreness.action == .reduceVolume)
        #expect(mildSoreness.target == TrainingSetTarget(loadKg: 100, reps: 10, sets: 1))
        #expect(mildEnergy.action == .reduceVolume)
        #expect(mildEnergy.target == TrainingSetTarget(loadKg: 100, reps: 10, sets: 1))
        #expect(severeSoreness.action == .deload)
        #expect(severeSoreness.target == TrainingSetTarget(loadKg: 90, reps: 10, sets: 1))
        #expect(severeEnergy.action == .deload)
        #expect(severeEnergy.target == TrainingSetTarget(loadKg: 90, reps: 10, sets: 1))
    }

    @Test("AC-3: recovery reduces multi-set volume without exceeding logged sets")
    func recoveryVolumeReducesMultiSetSessions() throws {
        let twoSetHistory = try [session(day: 1_760_000_000, loadKg: 100, reps: 10, rir: 2, setCount: 2)]
        let mildTwoSets = TrainingProgressionEngine.recommend(
            history: twoSetHistory,
            feedback: TrainingRecoveryFeedback(soreness: 4, energy: 4)
        )
        let severeTwoSets = TrainingProgressionEngine.recommend(
            history: twoSetHistory,
            feedback: TrainingRecoveryFeedback(soreness: 2, energy: 1)
        )
        #expect(mildTwoSets.target.sets == 1)
        #expect(severeTwoSets.target.sets == 1)

        let fourSetHistory = try [session(day: 1_760_000_000, loadKg: 100, reps: 10, rir: 2, setCount: 4)]
        let mildFourSets = TrainingProgressionEngine.recommend(
            history: fourSetHistory,
            feedback: TrainingRecoveryFeedback(soreness: 4, energy: 4)
        )
        #expect(mildFourSets.target.sets == 2)
    }

    @Test("AC-3: recovery derives working set count per matching exercise")
    func recoveryVolumeCountsMatchingExerciseSetsOnly() throws {
        let benchSet = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        let squatSets = try (0 ..< 3).map { _ in
            try ExerciseSetLog(
                exerciseName: "Back Squat",
                loadKg: 100,
                reps: 8,
                rir: 2,
                mindMuscleConnection: 3,
                perceivedTension: 3
            )
        }
        let mixedSession = WorkoutSession(
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 45,
            sets: [benchSet] + squatSets
        )
        let benchRecovery = TrainingProgressionEngine.recommend(
            history: [mixedSession],
            exerciseName: "Bench Press",
            feedback: TrainingRecoveryFeedback(soreness: 4, energy: 4)
        )
        let squatRecovery = TrainingProgressionEngine.recommend(
            history: [mixedSession],
            exerciseName: "Back Squat",
            feedback: TrainingRecoveryFeedback(soreness: 4, energy: 4)
        )
        #expect(benchRecovery.target.sets == 1)
        #expect(squatRecovery.target.sets == 2)
    }

    @Test("AC-3: MVS caps volume at two sets on every path")
    func minimumViableCapsVolume() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 100, reps: 12, rir: 1)]
        let progressed = TrainingProgressionEngine.recommend(history: history, isMinimumViableSession: true)
        let calibrated = TrainingProgressionEngine.recommend(history: [], isMinimumViableSession: true)
        let deloaded = TrainingProgressionEngine.recommend(
            history: history,
            feedback: TrainingRecoveryFeedback(soreness: 5, energy: 4),
            isMinimumViableSession: true
        )

        #expect(progressed.target.sets == 2)
        #expect(calibrated.target.sets == 2)
        #expect(deloaded.target.sets == 1)
    }

    @Test("AC-3: user override keeps deterministic reasoning visible without duplicating notes")
    func overrideKeepsReasoning() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 100, reps: 12, rir: 1)]
        let recommendation = TrainingProgressionEngine.recommend(history: history)
        let first = recommendation.overridden(loadKg: 95, reps: 10, sets: 4)
        let second = first.overridden(loadKg: 90, reps: 12, sets: 5)

        #expect(first.isOverridden)
        #expect(first.target.loadKg == 95)
        #expect(first.target.reps == 10)
        #expect(first.target.sets == 4)
        #expect(first.explanation.contains("override"))
        #expect(first.action == recommendation.action)
        #expect(second.explanation == first.explanation)
        #expect(second.target.sets == 5)
    }

    @Test("AC-3: recommendations match decision thresholds for every RIR and recovery pair")
    func recommendationInvariants() throws {
        let testLoads = [0.0, 0.3, 0.5, 50.0]
        for loggedLoad in testLoads {
            for rir in 0 ... 10 {
                for soreness in 1 ... 5 {
                    for energy in 1 ... 5 {
                        let history = try [session(
                            day: 1_760_000_000,
                            loadKg: loggedLoad,
                            reps: 10,
                            rir: rir
                        )]
                        let feedback = TrainingRecoveryFeedback(soreness: soreness, energy: energy)
                        let recommendation = TrainingProgressionEngine.recommend(
                            history: history,
                            feedback: feedback
                        )

                        let expectedAction: TrainingProgressionAction = if soreness >= 5 || energy <= 1 {
                            .deload
                        } else if soreness >= 4 || energy <= 2 {
                            .reduceVolume
                        } else if (1 ... 2).contains(rir) {
                            .addReps
                        } else {
                            .holdLoad
                        }

                        let recommendedLoad = try #require(recommendation.target.loadKg)
                        #expect(recommendation.action == expectedAction)
                        #expect(recommendation.target.sets >= 1)
                        #expect(recommendation.target.sets <= 3)
                        if feedback.isLowRecovery {
                            #expect(recommendation.target.sets == 1)
                            #expect(recommendedLoad <= loggedLoad)
                        }
                        #expect(recommendation.target.reps >= 1)
                        #expect(recommendation.target.reps <= TrainingProgressionEngine.maxTargetReps)
                        #expect(recommendedLoad >= 0)
                        #expect(!recommendation.explanation.isEmpty)
                    }
                }
            }
        }
    }

    @Test("AC-3: sorts history chronologically and deterministically breaks equal-timestamp ties")
    func sortsHistoryChronologicallyAndBreaksTies() throws {
        let earlier = try session(day: 1_760_000_000, loadKg: 80, reps: 8, rir: 2)
        let later = try session(day: 1_760_100_000, loadKg: 100, reps: 12, rir: 1)
        let recommendation = TrainingProgressionEngine.recommend(history: [later, earlier])

        #expect(recommendation.action == .progressLoad)
        #expect(recommendation.target.loadKg == 102.5)
        #expect(recommendation.basedOnSessionCount == 2)
        #expect(!WorkoutSession.chronologicalOrder(earlier, earlier))

        let lowID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let highID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let firstTie = try session(id: lowID, day: 1_760_200_000, loadKg: 60, reps: 8, rir: 2)
        let secondTie = try session(id: highID, day: 1_760_200_000, loadKg: 100, reps: 12, rir: 1)

        let forward = TrainingProgressionEngine.recommend(history: [firstTie, secondTie])
        let reversed = TrainingProgressionEngine.recommend(history: [secondTie, firstTie])

        #expect(forward.target.loadKg == 102.5)
        #expect(reversed.target.loadKg == 102.5)
    }
}

extension TrainingProgressionBoundaryTests {
    @Test("AC-3: severe recovery deload rounding never exceeds logged fractional or small loads")
    func severeDeloadRoundingNeverExceedsLoggedLoad() throws {
        let severe = TrainingRecoveryFeedback(soreness: 5, energy: 1)
        let cases: [(logged: Double, expected: Double)] = [
            (0.0, 0.0),
            (0.3, 0.0),
            (0.5, 0.0),
            (0.6, 0.5),
            (1.0, 0.5),
            (2.5, 2.0),
            (5.0, 4.5),
            (100.0, 90.0),
        ]

        for entry in cases {
            let history = try [session(day: 1_760_000_000, loadKg: entry.logged, reps: 10, rir: 2)]
            let recommendation = TrainingProgressionEngine.recommend(history: history, feedback: severe)
            let recommendedLoad = try #require(recommendation.target.loadKg)
            #expect(recommendation.action == .deload)
            #expect(recommendedLoad == entry.expected)
            #expect(recommendedLoad <= entry.logged)
        }
    }
}
