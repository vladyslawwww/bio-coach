import Foundation

extension ExerciseCatalog {
    static let specialtyExercises: [ExerciseDefinition] = [
        ExerciseDefinition(
            id: "pec_deck_fly",
            name: "Pec Deck Fly",
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 16,
            cue: "Keep chest proud and pause in the stretched position."
        ),
        ExerciseDefinition(
            id: "smith_incline_press",
            name: "Smith Machine Incline Press",
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps],
            equipment: .smithMachine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 12,
            cue: "Lower bar to upper chest with controlled touch."
        ),
        ExerciseDefinition(
            id: "straight_arm_pulldown",
            name: "Straight-Arm Cable Pulldown",
            primaryMuscle: .backLats,
            secondaryMuscles: [.triceps],
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 16,
            cue: "Hinge slightly forward and sweep bar toward thighs."
        ),
        ExerciseDefinition(
            id: "meadows_row",
            name: "Single-Arm Dumbbell Row",
            primaryMuscle: .backLats,
            secondaryMuscles: [.upperBack, .biceps],
            equipment: .dumbbell,
            stimulusToFatigueRatio: 4,
            jointStress: .low,
            minReps: 8,
            maxReps: 14,
            cue: "Brace on bench and row dumbbell smoothly toward hip."
        ),
        ExerciseDefinition(
            id: "tbar_chest_row",
            name: "Chest-Supported T-Bar Row",
            primaryMuscle: .upperBack,
            secondaryMuscles: [.backLats, .rearDelts, .biceps],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 12,
            cue: "Pull elbows wide and squeeze mid-back."
        ),
        ExerciseDefinition(
            id: "arnold_press",
            name: "Cable Front Raise",
            primaryMuscle: .frontDelts,
            equipment: .cable,
            stimulusToFatigueRatio: 4,
            jointStress: .low,
            minReps: 10,
            maxReps: 16,
            cue: "Raise smoothly to eye level without leaning back."
        ),
        ExerciseDefinition(
            id: "rear_delt_cable_fly",
            name: "Cross-Body Cable Rear Delt Fly",
            primaryMuscle: .rearDelts,
            secondaryMuscles: [.upperBack],
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 12,
            maxReps: 20,
            cue: "Sweep arms out along the line of the rear delt fibers."
        ),
        ExerciseDefinition(
            id: "ez_bar_curl",
            name: "EZ-Bar Bicep Curl",
            primaryMuscle: .biceps,
            secondaryMuscles: [.forearms],
            equipment: .barbell,
            stimulusToFatigueRatio: 4,
            jointStress: .low,
            minReps: 8,
            maxReps: 14,
            cue: "Keep shoulders still and control the full lowering phase."
        ),
        ExerciseDefinition(
            id: "close_grip_bench",
            name: "Close-Grip Bench Press",
            primaryMuscle: .triceps,
            secondaryMuscles: [.chest, .frontDelts],
            equipment: .barbell,
            stimulusToFatigueRatio: 4,
            jointStress: .moderate,
            minReps: 6,
            maxReps: 10,
            cue: "Shoulder-width grip, tuck elbows cleanly on descent."
        ),
        ExerciseDefinition(
            id: "pendulum_squat",
            name: "Pendulum Squat",
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 14,
            cue: "Full knee flexion with slow controlled bottom pause."
        ),
        ExerciseDefinition(
            id: "db_rdl",
            name: "Dumbbell Romanian Deadlift",
            primaryMuscle: .hamstrings,
            secondaryMuscles: [.glutes, .forearms],
            equipment: .dumbbell,
            stimulusToFatigueRatio: 4,
            jointStress: .low,
            minReps: 8,
            maxReps: 14,
            cue: "Keep dumbbells close to shins and stop when hips stop moving back."
        ),
        ExerciseDefinition(
            id: "ab_wheel_rollout",
            name: "Ab Wheel Rollout",
            primaryMuscle: .abs,
            secondaryMuscles: [.backLats],
            equipment: .bodyweight,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 15,
            cue: "Maintain posterior pelvic tilt and stop before lower back sags."
        ),
    ]
}
