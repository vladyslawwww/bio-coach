import BioCoachDomain
import Foundation
import Testing

@Suite("Workout routines and FitNotes set metadata")
struct WorkoutRoutineTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Routine upgrades retain fixed-target backups and round-trip new plan targets")
    func planTargetCompatibility() throws {
        let current = WorkoutRoutineExercise(
            exerciseName: "Bench Press",
            defaultReps: 8,
            maximumReps: 12,
            targetRIR: 2,
            coachingCue: "Keep both feet planted.",
            demoImage: "https://upload.wikimedia.org/wikipedia/commons/a.jpg",
            demoSource: "https://en.wikipedia.org/?curid=14",
            demoVideo: "https://www.youtube.com/watch?v=abcdefghijk"
        )
        let encoded = try JSONEncoder().encode(current)
        #expect(try JSONDecoder().decode(WorkoutRoutineExercise.self, from: encoded) == current)
        var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacy.removeValue(forKey: "maximumReps")
        legacy.removeValue(forKey: "targetRIR")
        for key in ["coachingCue", "demoImage", "demoSource", "demoVideo"] {
            legacy.removeValue(forKey: key)
        }
        let data = try JSONSerialization.data(withJSONObject: legacy)
        let restored = try JSONDecoder().decode(WorkoutRoutineExercise.self, from: data)
        #expect(restored.defaultReps == 8)
        #expect(restored.maximumReps == nil)
        #expect(restored.targetRIR == nil)
        #expect(restored.demoVideo == nil)
        #expect(restored.coachingCue == nil)
    }

    @Test("Builds a routine from a logged workout preserving unique order and ignoring warmups for defaults")
    func buildRoutineFromSession() throws {
        let sets = try [
            makeSet("Incline Dumbbell Press", load: 15, reps: 12, warmup: true),
            makeSet("Incline Dumbbell Press", load: 30, reps: 10),
            makeSet("Incline Dumbbell Press", load: 32.5, reps: 8),
            makeSet("Lat Pulldown", load: 60, reps: 10),
        ]
        let session = WorkoutSession(startedAt: fixedDate, durationMinutes: 45, sets: sets)
        let routine = WorkoutRoutine.from(session: session, name: "Upper A", updatedAt: fixedDate)

        #expect(routine.name == "Upper A")
        #expect(routine.exercises.map(\.exerciseName) == ["Incline Dumbbell Press", "Lat Pulldown"])
        #expect(routine.exercises[0].defaultSets == 2)
        #expect(routine.exercises[0].defaultReps == 8)
        #expect(routine.exercises[0].defaultLoadKg == 32.5)
        #expect(routine.exercises[1].defaultSets == 1)
        #expect(routine.exercises[1].defaultLoadKg == 60)
    }

    @Test("A bodyweight set logged without load leaves the routine load empty")
    func zeroLoadHasNoDefault() throws {
        let session = try WorkoutSession(
            startedAt: fixedDate,
            durationMinutes: 20,
            sets: [makeSet("Pull-Up", load: 0, reps: 8)]
        )
        let routine = WorkoutRoutine.from(session: session, name: "Bodyweight", updatedAt: fixedDate)
        #expect(routine.exercises.count == 1)
        #expect(routine.exercises.first?.defaultLoadKg == nil)
    }

    private func makeSet(
        _ name: String,
        load: Double,
        reps: Int,
        warmup: Bool = false
    ) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            loadKg: load,
            reps: reps,
            rir: warmup ? 5 : 2,
            mindMuscleConnection: 4,
            perceivedTension: 4,
            isWarmup: warmup
        )
    }

    @Test("Starter presets provide Upper, Lower, and 15 minutes templates offline")
    func starterPresetsAreUsableOffline() {
        let presets = WorkoutRoutine.starterPresets(now: fixedDate)
        #expect(presets.count == 3)
        #expect(presets.allSatisfy { !$0.exercises.isEmpty })
        #expect(presets.contains { $0.name == "15 minutes" })
    }

    @Test("ExerciseSetLog decodes legacy JSON without warmup or note fields and computes set volume")
    func backwardCompatibleSetDecoding() throws {
        let legacyJSON = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "exerciseName": "Bench Press",
          "loadKg": 80,
          "reps": 8,
          "rir": 2,
          "mindMuscleConnection": 4,
          "perceivedTension": 4
        }
        """
        let decoded = try JSONDecoder().decode(ExerciseSetLog.self, from: Data(legacyJSON.utf8))
        #expect(decoded.isWarmup == false)
        #expect(decoded.note == nil)
        #expect(decoded.setVolumeKg == 640)
    }
}
