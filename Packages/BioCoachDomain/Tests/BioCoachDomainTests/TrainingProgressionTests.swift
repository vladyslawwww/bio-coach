import BioCoachDomain
import Foundation
import Testing

@Suite("Training progression and gym ROI")
struct TrainingProgressionTests {
    @Test("AC-1: low energy asks a focused question only when training is planned")
    func asksOnlyWhenLowEnergyCanAffectTraining() {
        #expect(TrainingRecoveryFeedback.shouldAskPlanQuestion(energyScore: 2, hasPlannedTraining: true))
        #expect(!TrainingRecoveryFeedback.shouldAskPlanQuestion(energyScore: 3, hasPlannedTraining: true))
        #expect(!TrainingRecoveryFeedback.shouldAskPlanQuestion(energyScore: 1, hasPlannedTraining: false))
        #expect(!TrainingRecoveryFeedback.shouldAskPlanQuestion(energyScore: nil, hasPlannedTraining: true))
    }

    private func session(
        id: UUID = UUID(),
        day: TimeInterval,
        exercise: String = "Back Squat",
        loadKg: Double,
        reps: Int,
        rir: Int,
        isMVS: Bool = false
    ) throws -> WorkoutSession {
        let set = try ExerciseSetLog(
            exerciseName: exercise,
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        return WorkoutSession(
            id: id,
            startedAt: Date(timeIntervalSince1970: day),
            durationMinutes: 45,
            sets: [set],
            isMinimumViableSession: isMVS
        )
    }

    @Test("AC-3: no history calibrates without inventing a load")
    func calibratesWithoutHistory() {
        let recommendation = TrainingProgressionEngine.recommend(history: [])

        #expect(recommendation.action == .calibrate)
        #expect(recommendation.target.loadKg == nil)
        #expect(recommendation.target.reps == 10)
        #expect(recommendation.target.sets == 3)
        #expect(recommendation.basedOnSessionCount == 0)
        #expect(!recommendation.isOverridden)
    }

    @Test("AC-3: top of rep range near failure adds a conservative load increment")
    func progressesLoadAtTopOfRepRange() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 100, reps: 12, rir: 1)]
        let recommendation = TrainingProgressionEngine.recommend(history: history)

        #expect(recommendation.action == .progressLoad)
        #expect(recommendation.target.loadKg == 102.5)
        #expect(recommendation.target.reps == 8)
        #expect(recommendation.target.sets == 3)
        #expect(recommendation.basedOnSessionCount == 1)
        #expect(recommendation.explanation.contains("2.5 kg"))
    }

    @Test("AC-3: light loads fall back to reps instead of jumping over ten percent")
    func lightLoadFallsBackToRepsInsteadOfDoubling() throws {
        let veryLight = try [session(day: 1_760_000_000, loadKg: 2.5, reps: 12, rir: 1)]
        let veryLightRec = TrainingProgressionEngine.recommend(history: veryLight)
        #expect(veryLightRec.action == .addReps)
        #expect(veryLightRec.target.loadKg == 2.5)
        #expect(veryLightRec.target.reps == 14)

        let justBelowThreshold = try [session(day: 1_760_000_000, loadKg: 22.5, reps: 12, rir: 1)]
        let belowRec = TrainingProgressionEngine.recommend(history: justBelowThreshold)
        #expect(belowRec.action == .addReps)
        #expect(belowRec.target.loadKg == 22.5)
        #expect(belowRec.target.reps == 14)

        let exactThreshold = try [session(day: 1_760_000_000, loadKg: 25.0, reps: 12, rir: 1)]
        let thresholdRec = TrainingProgressionEngine.recommend(history: exactThreshold)
        #expect(thresholdRec.action == .progressLoad)
        #expect(thresholdRec.target.loadKg == 27.5)
        #expect(thresholdRec.target.reps == 8)

        let lightAtCap = try [session(day: 1_760_000_000, loadKg: 2.5, reps: 50, rir: 1)]
        let lightCapRec = TrainingProgressionEngine.recommend(history: lightAtCap)
        #expect(lightCapRec.action == .holdLoad)
        #expect(lightCapRec.target.loadKg == 2.5)
        #expect(lightCapRec.target.reps == 50)
    }

    @Test("AC-3: mid-range reps near failure keep load and add reps within bounds")
    func addsRepsMidRangeAndRespectsBoundaries() throws {
        let heavyBelowRange = try [session(day: 1_760_000_000, loadKg: 80, reps: 7, rir: 2)]
        let heavyRec = TrainingProgressionEngine.recommend(history: heavyBelowRange)
        #expect(heavyRec.action == .holdLoad)
        #expect(heavyRec.target.loadKg == 80)
        #expect(heavyRec.target.reps == 7)

        let bottomBoundary = try [session(day: 1_760_000_000, loadKg: 80, reps: 8, rir: 2)]
        let bottomRec = TrainingProgressionEngine.recommend(history: bottomBoundary)
        #expect(bottomRec.action == .addReps)
        #expect(bottomRec.target.loadKg == 80)
        #expect(bottomRec.target.reps == 10)

        let nearTop = try [session(day: 1_760_000_000, loadKg: 80, reps: 11, rir: 2)]
        let nearTopRec = TrainingProgressionEngine.recommend(history: nearTop)
        #expect(nearTopRec.action == .addReps)
        #expect(nearTopRec.target.loadKg == 80)
        #expect(nearTopRec.target.reps == 12)
    }

    @Test("AC-3: RIR boundaries hold at 0 RIR failure and at 3 or higher RIR")
    func rirDecisionBoundaries() throws {
        let failure = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 80, reps: 12, rir: 0)]
        )
        #expect(failure.action == .holdLoad)
        #expect(failure.target.loadKg == 80)
        #expect(failure.target.reps == 12)
        #expect(failure.explanation.contains("0 RIR"))

        let oneRIR = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 80, reps: 10, rir: 1)]
        )
        #expect(oneRIR.action == .addReps)

        let twoRIR = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 80, reps: 10, rir: 2)]
        )
        #expect(twoRIR.action == .addReps)

        let threeRIR = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 80, reps: 10, rir: 3)]
        )
        #expect(threeRIR.action == .holdLoad)
        #expect(!threeRIR.explanation.contains("far from failure"))

        let fourRIR = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 80, reps: 10, rir: 4)]
        )
        #expect(fourRIR.action == .holdLoad)
        #expect(!fourRIR.explanation.contains("far from failure"))

        let fiveRIR = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 80, reps: 10, rir: 5)]
        )
        #expect(fiveRIR.action == .holdLoad)
        #expect(fiveRIR.explanation.contains("far from failure"))
    }

    @Test("AC-3: bodyweight progression respects effort, 50-rep cap, and Int.max without overflow")
    func bodyweightProgressionBounds() throws {
        let standard = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 0, reps: 12, rir: 1)]
        )
        #expect(standard.action == .addReps)
        #expect(standard.target.loadKg == 0)
        #expect(standard.target.reps == 14)

        let atFailure = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 0, reps: 12, rir: 0)]
        )
        #expect(atFailure.action == .holdLoad)
        #expect(atFailure.target.reps == 12)

        let moderateRIR = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 0, reps: 12, rir: 3)]
        )
        #expect(moderateRIR.action == .holdLoad)
        #expect(moderateRIR.target.reps == 12)

        let nearCap = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 0, reps: 49, rir: 1)]
        )
        #expect(nearCap.action == .addReps)
        #expect(nearCap.target.reps == 50)

        let atCap = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 0, reps: 50, rir: 1)]
        )
        #expect(atCap.action == .holdLoad)
        #expect(atCap.target.reps == 50)

        let overflowInput = try TrainingProgressionEngine.recommend(
            history: [session(day: 1_760_000_000, loadKg: 0, reps: Int.max, rir: 1)]
        )
        #expect(overflowInput.action == .holdLoad)
        #expect(overflowInput.target.reps == 50)
    }

    @Test("AC-3: large finite loads format without trapping and non-finite loads are rejected")
    func largeFiniteLoadsDoNotTrap() throws {
        let hugeHistory = try [session(day: 1_760_000_000, loadKg: 1e20, reps: 12, rir: 1)]
        let progressed = TrainingProgressionEngine.recommend(history: hugeHistory)
        #expect(progressed.action == .progressLoad)
        #expect(progressed.target.loadKg?.isFinite == true)
        #expect(!progressed.explanation.isEmpty)

        let deloaded = TrainingProgressionEngine.recommend(
            history: hugeHistory,
            feedback: TrainingRecoveryFeedback(soreness: 5, energy: 4)
        )
        #expect(deloaded.action == .deload)
        #expect(deloaded.target.loadKg?.isFinite == true)

        #expect(throws: DomainValidationError.negativeLoad(.infinity)) {
            _ = try ExerciseSetLog(
                exerciseName: "Back Squat",
                loadKg: .infinity,
                reps: 8,
                rir: 2,
                mindMuscleConnection: 3,
                perceivedTension: 3
            )
        }
    }
}
