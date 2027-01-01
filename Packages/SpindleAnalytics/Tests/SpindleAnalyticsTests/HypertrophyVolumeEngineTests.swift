import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Weekly volume for each muscle")
struct HypertrophyVolumeEngineTests {
    private let now = Date(timeIntervalSince1970: 1_760_604_800)

    private func set(
        _ exercise: String = "Incline Dumbbell Press",
        rir: Int = 2,
        isWarmup: Bool = false,
        muscle: MuscleGroup? = nil
    ) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: exercise,
            loadKg: 32,
            reps: 10,
            rir: rir,
            mindMuscleConnection: 4,
            perceivedTension: 5,
            muscleGroup: muscle,
            isWarmup: isWarmup
        )
    }

    private func volume(
        _ sets: [ExerciseSetLog], secondsAgo: Double = 0
    ) -> [MuscleGroup: MuscleVolumeSummary] {
        let session = WorkoutSession(
            startedAt: now.addingTimeInterval(-secondsAgo), durationMinutes: 45, sets: sets
        )
        let summary = HypertrophyVolumeEngine.summarize(sessions: [session], referenceDate: now)
        return Dictionary(uniqueKeysWithValues: summary.map { ($0.muscleGroup, $0) })
    }

    @Test("Main muscles count whole sets and assisting muscles count half")
    func directAndIndirectSets() throws {
        let muscles = try volume([set(), set(rir: 4), set("Cable Tricep Pushdown")])
        #expect(muscles[.chest]?.directSets == 2)
        #expect(muscles[.triceps]?.directSets == 1)
        #expect(muscles[.triceps]?.indirectSets == 1)
        #expect(muscles[.triceps]?.effectiveSets == 2)
        #expect(muscles[.chest]?.zone == .belowMaintenance)
        #expect(muscles[.calves] == nil)
    }

    @Test("Warm-ups and sets far from failure are not hard sets")
    func easySets() throws {
        #expect(try volume([set(rir: 5), set(isWarmup: true)]).isEmpty)
    }

    @Test("A custom exercise counts toward the muscle it was saved with")
    func customExercise() throws {
        let muscles = try volume([set("Garage contraption", muscle: .quads), set("Unknown thing")])
        #expect(muscles[.quads]?.directSets == 1)
        #expect(muscles.count == 1)
    }

    @Test("The week covers exactly the last 7 days")
    func week() throws {
        #expect(try volume([set()], secondsAgo: 7 * 86400)[.chest]?.directSets == 1)
        #expect(try volume([set()], secondsAgo: 7 * 86400 + 1).isEmpty)
        #expect(try volume([set()], secondsAgo: -1).isEmpty)
    }

    @Test("Each zone starts exactly at its landmark", arguments: [
        (3.9, VolumeZone.belowMaintenance), (4, .maintenance), (7.9, .maintenance),
        (8, .productive), (17.9, .productive), (18, .nearLimit), (22, .nearLimit), (22.1, .overLimit),
    ])
    func zones(sets: Double, zone: VolumeZone) {
        let landmarks = VolumeLandmarks(mv: 4, mev: 8, mavLow: 12, mavHigh: 18, mrv: 22)
        #expect(HypertrophyVolumeEngine.classify(effectiveSets: sets, landmarks: landmarks) == zone)
    }

    @Test("Hard sets without a known muscle are counted, and the saved muscle wins over a similar name")
    func unassigned() throws {
        let sets = try [set("Unknown thing"), set("Unknown thing", isWarmup: true), set(muscle: .frontDelts)]
        let session = WorkoutSession(startedAt: now, durationMinutes: 45, sets: sets)
        #expect(HypertrophyVolumeEngine.unassignedSets(sessions: [session], referenceDate: now) == 1)
        let muscles = try volume([set(muscle: .frontDelts)])
        #expect(muscles[.frontDelts]?.directSets == 1)
        #expect(muscles[.chest]?.directSets != 1)
    }
}
