import Foundation

extension ExerciseCatalog {
    static let upperPushExercises: [ExerciseDefinition] = [
        ExerciseDefinition(
            id: "incline_db_press",
            name: "Incline Dumbbell Press",
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps],
            equipment: .dumbbell,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 12,
            cue: "Deep stretch at the bottom with 2-second eccentric."
        ),
        ExerciseDefinition(
            id: "flat_bb_bench",
            name: "Flat Barbell Bench Press",
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps],
            equipment: .barbell,
            stimulusToFatigueRatio: 4,
            jointStress: .moderate,
            minReps: 6,
            maxReps: 10,
            cue: "Touch mid-chest with a brief pause before driving up."
        ),
        ExerciseDefinition(
            id: "machine_chest_press",
            name: "Machine Chest Press",
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 15,
            cue: "Pin shoulder blades back and control the stretched position."
        ),
        ExerciseDefinition(
            id: "cable_chest_fly",
            name: "Seated Cable Fly",
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts],
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 18,
            cue: "Keep a soft elbow bend and sweep across the midline."
        ),
        ExerciseDefinition(
            id: "weighted_dip",
            name: "Chest Dip",
            primaryMuscle: .chest,
            secondaryMuscles: [.triceps, .frontDelts],
            equipment: .bodyweight,
            stimulusToFatigueRatio: 4,
            jointStress: .high,
            minReps: 6,
            maxReps: 12,
            cue: "Lean torso slightly forward and control depth."
        ),
        ExerciseDefinition(
            id: "seated_db_ohp",
            name: "Seated Dumbbell Overhead Press",
            primaryMuscle: .frontDelts,
            secondaryMuscles: [.triceps, .sideDelts],
            equipment: .dumbbell,
            stimulusToFatigueRatio: 4,
            jointStress: .moderate,
            minReps: 8,
            maxReps: 12,
            cue: "Lower dumbbells to ear level in the scapular plane."
        ),
        ExerciseDefinition(
            id: "machine_shoulder_press",
            name: "Machine Shoulder Press",
            primaryMuscle: .frontDelts,
            secondaryMuscles: [.triceps, .sideDelts],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 15,
            cue: "Press smoothly without shrugging upper traps."
        ),
        ExerciseDefinition(
            id: "cable_lateral_raise",
            name: "Cable Lateral Raise",
            primaryMuscle: .sideDelts,
            secondaryMuscles: [.upperBack],
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 12,
            maxReps: 20,
            cue: "Set pulley at wrist height for maximum stretch tension."
        ),
        ExerciseDefinition(
            id: "db_lateral_raise",
            name: "Dumbbell Lateral Raise",
            primaryMuscle: .sideDelts,
            secondaryMuscles: [.upperBack],
            equipment: .dumbbell,
            stimulusToFatigueRatio: 4,
            jointStress: .low,
            minReps: 12,
            maxReps: 20,
            cue: "Lead with elbows in the scapular plane, no swinging."
        ),
        ExerciseDefinition(
            id: "machine_lateral_raise",
            name: "Machine Lateral Raise",
            primaryMuscle: .sideDelts,
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 18,
            cue: "Pause briefly at shoulder height and lower slowly."
        ),
        ExerciseDefinition(
            id: "overhead_cable_tricep",
            name: "Overhead Cable Tricep Extension",
            primaryMuscle: .triceps,
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 16,
            cue: "Full elbow flexion behind head to bias the long head."
        ),
        ExerciseDefinition(
            id: "cable_tricep_pushdown",
            name: "Cable Tricep Pushdown",
            primaryMuscle: .triceps,
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 18,
            cue: "Keep elbows pinned to ribs and lock out cleanly."
        ),
        ExerciseDefinition(
            id: "ez_skullcrusher",
            name: "Incline EZ-Bar Skullcrusher",
            primaryMuscle: .triceps,
            equipment: .barbell,
            stimulusToFatigueRatio: 4,
            jointStress: .moderate,
            minReps: 8,
            maxReps: 14,
            cue: "Lower behind the crown of the head for deep stretch."
        ),
    ]
}
