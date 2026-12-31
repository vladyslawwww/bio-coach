import Foundation

extension ExerciseCatalog {
    static let lowerAndCoreExercises: [ExerciseDefinition] = [
        ExerciseDefinition(
            id: "hack_squat",
            name: "Hack Squat",
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 12,
            cue: "Max knee flexion with controlled descent and zero bounce."
        ),
        ExerciseDefinition(
            id: "back_squat",
            name: "Back Squat",
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes, .abs],
            equipment: .barbell,
            stimulusToFatigueRatio: 4,
            jointStress: .high,
            minReps: 6,
            maxReps: 10,
            cue: "Brace trunk, sink below parallel, drive knees smoothly."
        ),
        ExerciseDefinition(
            id: "leg_press",
            name: "45-Degree Leg Press",
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 15,
            cue: "Low foot placement, keep lower back glued to pad."
        ),
        ExerciseDefinition(
            id: "leg_extension",
            name: "Seated Leg Extension",
            primaryMuscle: .quads,
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 18,
            cue: "Pause briefly at peak contraction and control the stretch."
        ),
        ExerciseDefinition(
            id: "bulgarian_split_squat",
            name: "Bulgarian Split Squat",
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes],
            equipment: .dumbbell,
            stimulusToFatigueRatio: 4,
            jointStress: .moderate,
            minReps: 8,
            maxReps: 14,
            cue: "Drop back knee straight down for deep quad and glute stretch."
        ),
        ExerciseDefinition(
            id: "romanian_deadlift",
            name: "Romanian Deadlift",
            primaryMuscle: .hamstrings,
            secondaryMuscles: [.glutes, .upperBack],
            equipment: .barbell,
            stimulusToFatigueRatio: 4,
            jointStress: .moderate,
            minReps: 6,
            maxReps: 10,
            cue: "Push hips straight back until hamstrings reach full tension."
        ),
        ExerciseDefinition(
            id: "seated_leg_curl",
            name: "Seated Leg Curl",
            primaryMuscle: .hamstrings,
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 16,
            cue: "Lock lap pad firmly to train hamstrings at long muscle length."
        ),
        ExerciseDefinition(
            id: "lying_leg_curl",
            name: "Lying Leg Curl",
            primaryMuscle: .hamstrings,
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 16,
            cue: "Keep hips pressed into bench throughout every rep."
        ),
        ExerciseDefinition(
            id: "hip_thrust",
            name: "Barbell Hip Thrust",
            primaryMuscle: .glutes,
            secondaryMuscles: [.hamstrings, .quads],
            equipment: .barbell,
            stimulusToFatigueRatio: 4,
            jointStress: .low,
            minReps: 8,
            maxReps: 14,
            cue: "Posterior pelvic tilt at lockout with a 1-second hold."
        ),
        ExerciseDefinition(
            id: "cable_glute_kickback",
            name: "Cable Glute Kickback",
            primaryMuscle: .glutes,
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 12,
            maxReps: 18,
            cue: "Extend hip smoothly without arching the lower back."
        ),
        ExerciseDefinition(
            id: "smith_lunge",
            name: "Smith Machine Deficit Lunge",
            primaryMuscle: .glutes,
            secondaryMuscles: [.quads],
            equipment: .smithMachine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 14,
            cue: "Long stride and deep hip flexion under full control."
        ),
        ExerciseDefinition(
            id: "standing_calf_raise",
            name: "Standing Calf Raise",
            primaryMuscle: .calves,
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 18,
            cue: "Pause 2 seconds at the bottom stretch to remove Achilles bounce."
        ),
        ExerciseDefinition(
            id: "leg_press_calf_raise",
            name: "Leg Press Calf Raise",
            primaryMuscle: .calves,
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 12,
            maxReps: 20,
            cue: "Straight knees, full stretch at bottom, hard lockout."
        ),
        ExerciseDefinition(
            id: "cable_crunch",
            name: "Kneeling Cable Crunch",
            primaryMuscle: .abs,
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 18,
            cue: "Flex the spine toward the pelvis rather than hinging at hips."
        ),
        ExerciseDefinition(
            id: "hanging_leg_raise",
            name: "Hanging Leg Raise",
            primaryMuscle: .abs,
            secondaryMuscles: [.forearms],
            equipment: .bodyweight,
            stimulusToFatigueRatio: 4,
            jointStress: .low,
            minReps: 8,
            maxReps: 15,
            cue: "Curl pelvis upward slowly with zero momentum."
        ),
    ]
}
