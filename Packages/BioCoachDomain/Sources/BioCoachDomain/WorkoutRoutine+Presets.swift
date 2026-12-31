public import Foundation

public extension WorkoutRoutine {
    /// Built-in starter routines so a first-time user can start training in 2 taps offline.
    static func starterPresets(now: Date) -> [Self] {
        [upperPreset(now: now), lowerPreset(now: now), mvsPreset(now: now)]
    }

    private static func upperPreset(now: Date) -> Self {
        Self(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111101") ?? UUID(),
            name: "Upper Body",
            exercises: [
                presetItem("Incline Dumbbell Press", sets: 3, reps: 10),
                presetItem("Lat Pulldown", sets: 3, reps: 10),
                presetItem("Seated Cable Row", sets: 3, reps: 12),
                presetItem("Cable Lateral Raise", sets: 3, reps: 15),
                presetItem("Incline Dumbbell Curl", sets: 2, reps: 12),
            ],
            notes: "Balanced push and pull upper day",
            updatedAt: now
        )
    }

    private static func lowerPreset(now: Date) -> Self {
        Self(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111102") ?? UUID(),
            name: "Lower Body",
            exercises: [
                presetItem("Barbell Back Squat", sets: 3, reps: 8),
                presetItem("Romanian Deadlift", sets: 3, reps: 10),
                presetItem("Leg Press", sets: 3, reps: 12),
                presetItem("Seated Leg Curl", sets: 3, reps: 12),
                presetItem("Standing Calf Raise", sets: 3, reps: 15),
            ],
            notes: "Quads, hamstrings, glutes, and calves",
            updatedAt: now
        )
    }

    private static func mvsPreset(now: Date) -> Self {
        Self(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111103") ?? UUID(),
            name: "15 minutes",
            exercises: [
                presetItem("Incline Dumbbell Press", sets: 2, reps: 10, rest: 60),
                presetItem("Chest-Supported Machine Row", sets: 2, reps: 10, rest: 60),
                presetItem("Leg Press", sets: 2, reps: 12, rest: 60),
            ],
            notes: "Minimum Viable Session for low-energy days",
            updatedAt: now
        )
    }

    private static func presetItem(
        _ name: String,
        sets: Int,
        reps: Int,
        rest: Int = 90
    ) -> WorkoutRoutineExercise {
        WorkoutRoutineExercise(exerciseName: name, defaultSets: sets, defaultReps: reps, restSeconds: rest)
    }
}
