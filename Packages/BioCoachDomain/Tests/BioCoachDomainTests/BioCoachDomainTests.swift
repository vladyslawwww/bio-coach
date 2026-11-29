import BioCoachDomain
import Foundation
import Testing

@Suite("BioCoachDomain Invariants")
struct BioCoachDomainTests {
    @Test("AC-DOM-1: ExerciseSetLog validates bounds and supports 0kg bodyweight and 1-rep sets")
    func validatesSetLogBoundsAndEdgeCases() throws {
        let bodyweightOneRep = try ExerciseSetLog(
            exerciseName: "Weighted Dip",
            loadKg: 0,
            reps: 1,
            rir: 3,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        #expect(bodyweightOneRep.stimulusQuality == 1.0)
        #expect(bodyweightOneRep.estimatedOneRepMaxKg == 0)

        let heavySingle = try ExerciseSetLog(
            exerciseName: "Deadlift",
            loadKg: 140,
            reps: 1,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 5
        )
        #expect(heavySingle.estimatedOneRepMaxKg == 140)

        let lightWarmup = try ExerciseSetLog(
            exerciseName: "Deadlift",
            loadKg: 60,
            reps: 8,
            rir: 5,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        #expect(lightWarmup.stimulusQuality < bodyweightOneRep.stimulusQuality)
    }

    @Test("AC-DOM-1B: ExerciseSetLog rejects empty names and out-of-range RIR")
    func rejectsInvalidSetInputs() {
        #expect(throws: DomainValidationError.emptyExerciseName) {
            _ = try ExerciseSetLog(
                exerciseName: "   ",
                loadKg: 20,
                reps: 8,
                rir: 2,
                mindMuscleConnection: 4,
                perceivedTension: 4
            )
        }
        #expect(throws: DomainValidationError.outOfRange(field: "rir", value: -1, min: 0, max: 10)) {
            _ = try ExerciseSetLog(
                exerciseName: "Squat",
                loadKg: 100,
                reps: 5,
                rir: -1,
                mindMuscleConnection: 4,
                perceivedTension: 5
            )
        }
    }

    @Test("AC-DOM-2: WorkoutSession averages stimulus quality across multiple sets")
    func averagesStimulusAcrossMultipleSets() throws {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let hardSet = try ExerciseSetLog(
            exerciseName: "Incline Press",
            loadKg: 32,
            reps: 10,
            rir: 1,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        let moderateSet = try ExerciseSetLog(
            exerciseName: "Incline Press",
            loadKg: 24,
            reps: 12,
            rir: 5,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        let session = WorkoutSession(startedAt: day, durationMinutes: 45, sets: [hardSet, moderateSet])
        #expect(session.averageStimulusQuality > 0.65)
        #expect(session.averageStimulusQuality < 0.85)
    }

    @Test("AC-DOM-3: GymMembershipROI computes cost per visit and handles zero visits safely")
    func gymROICalculation() {
        let zeroVisits = GymMembershipROI(monthlyFee: 200, currencyCode: "PLN", visitsInPeriod: 0)
        #expect(zeroVisits.costPerVisit == nil)

        let activeMonth = GymMembershipROI(monthlyFee: 200, currencyCode: "PLN", visitsInPeriod: 16)
        #expect(activeMonth.costPerVisit == 12.5)
    }

    @Test("AC-DOM-4: CoachPillarScores clamps out-of-range values to 0...100")
    func pillarScoreClamping() {
        let scores = CoachPillarScores(
            physique: 120,
            longevity: -5,
            strength: 80,
            consistency: 75,
            readiness: 60
        )
        #expect(scores.physique == 100)
        #expect(scores.longevity == 0)
        #expect((0 ... 100).contains(scores.overall))
    }

    @Test("AC-DOM-5: HeartMetrics validates non-negative values and surfaces getters on snapshot")
    func heartMetricsValidationAndGetters() {
        let heart = HeartMetrics(restingHeartRateBpm: 54.0, hrvMilliseconds: 68.0)
        #expect(heart.restingHeartRateBpm == 54.0)
        #expect(heart.hrvMilliseconds == 68.0)
        #expect(heart.restingHeartRateBPM == 54.0)
        #expect(heart.hrvSDNNMs == 68.0)

        let clamped = HeartMetrics(restingHeartRateBpm: -10.0, hrvMilliseconds: -5.0)
        #expect(clamped.restingHeartRateBpm == 0.0)
        #expect(clamped.hrvMilliseconds == 0.0)

        let snapshot = DailyHealthSnapshot(
            id: "2026-11-28",
            day: Date(timeIntervalSince1970: 1_760_000_000),
            steps: 8000,
            activeEnergyKcal: 450,
            heart: heart
        )
        #expect(snapshot.heart == heart)
        #expect(snapshot.restingHeartRateBpm == 54.0)
        #expect(snapshot.hrvMilliseconds == 68.0)
    }

    @Test("AC-DOM-6: ExerciseSetLog stimulusQuality treats RIR 0...3 as maximal 1.0 factor")
    func stimulusQualityRIRBoundary() throws {
        let setRIR2 = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        let setRIR3 = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 3,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        let setRIR4 = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 4,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        #expect(setRIR2.stimulusQuality == 1.0)
        #expect(setRIR3.stimulusQuality == 1.0)
        #expect(setRIR4.stimulusQuality < 1.0)
    }
}
