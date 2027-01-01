import Foundation

extension ExerciseCatalog {
    static let upperPullAndArmExercises: [ExerciseDefinition] = [
        ExerciseDefinition(
            id: "lat_pulldown",
            name: "Neutral-Grip Lat Pulldown",
            primaryMuscle: .backLats,
            secondaryMuscles: [.biceps, .upperBack],
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 14,
            cue: "Drive elbows down toward hips and stretch fully at top."
        ),
        ExerciseDefinition(
            id: "pull_up",
            name: "Pull-Up",
            primaryMuscle: .backLats,
            secondaryMuscles: [.biceps, .upperBack, .forearms],
            equipment: .bodyweight,
            stimulusToFatigueRatio: 4,
            jointStress: .moderate,
            minReps: 6,
            maxReps: 12,
            cue: "Full dead hang stretch between reps."
        ),
        ExerciseDefinition(
            id: "single_arm_cable_lat_row",
            name: "Single-Arm Cable Lat Row",
            primaryMuscle: .backLats,
            secondaryMuscles: [.biceps],
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 15,
            cue: "Keep elbow tucked close to torso and pull to hip."
        ),
        ExerciseDefinition(
            id: "chest_supported_row",
            name: "Chest-Supported Machine Row",
            primaryMuscle: .upperBack,
            secondaryMuscles: [.backLats, .biceps, .rearDelts],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 14,
            cue: "Protract scapulae fully on the stretch, squeeze at top."
        ),
        ExerciseDefinition(
            id: "barbell_bent_row",
            name: "Barbell Bent-Over Row",
            primaryMuscle: .upperBack,
            secondaryMuscles: [.backLats, .biceps, .hamstrings],
            equipment: .barbell,
            stimulusToFatigueRatio: 3,
            jointStress: .high,
            minReps: 6,
            maxReps: 10,
            cue: "Brace hinge angle and pull bar to lower ribs."
        ),
        ExerciseDefinition(
            id: "seated_cable_row",
            name: "Wide-Grip Seated Cable Row",
            primaryMuscle: .upperBack,
            secondaryMuscles: [.rearDelts, .biceps],
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 15,
            cue: "Flare elbows 45 degrees and pause on sternum."
        ),
        ExerciseDefinition(
            id: "reverse_pec_deck",
            name: "Reverse Pec Deck",
            primaryMuscle: .rearDelts,
            secondaryMuscles: [.upperBack],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 12,
            maxReps: 20,
            cue: "Push hands outward in an arc rather than pinching traps."
        ),
        ExerciseDefinition(
            id: "cable_face_pull",
            name: "Cable Face Pull",
            primaryMuscle: .rearDelts,
            secondaryMuscles: [.upperBack],
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 12,
            maxReps: 20,
            cue: "Pull rope toward forehead with external rotation."
        ),
        ExerciseDefinition(
            id: "incline_db_curl",
            name: "Incline Dumbbell Curl",
            primaryMuscle: .biceps,
            secondaryMuscles: [.forearms],
            equipment: .dumbbell,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 16,
            cue: "Keep elbows behind torso for deep stretched tension."
        ),
        ExerciseDefinition(
            id: "bayesian_cable_curl",
            name: "Bayesian Cable Curl",
            primaryMuscle: .biceps,
            secondaryMuscles: [.forearms],
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 16,
            cue: "Step ahead of low pulley so peak tension hits stretched biceps."
        ),
        ExerciseDefinition(
            id: "preacher_curl",
            name: "Machine Preacher Curl",
            primaryMuscle: .biceps,
            secondaryMuscles: [.forearms],
            equipment: .machine,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 8,
            maxReps: 15,
            cue: "Control the bottom stretch without bouncing."
        ),
        ExerciseDefinition(
            id: "hammer_curl",
            name: "Dumbbell Hammer Curl",
            primaryMuscle: .forearms,
            secondaryMuscles: [.biceps],
            equipment: .dumbbell,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 10,
            maxReps: 18,
            cue: "Neutral grip, strict elbow position, slow lowering."
        ),
        ExerciseDefinition(
            id: "cable_wrist_curl",
            name: "Cable Wrist Curl",
            primaryMuscle: .forearms,
            equipment: .cable,
            stimulusToFatigueRatio: 5,
            jointStress: .low,
            minReps: 12,
            maxReps: 20,
            cue: "Let fingers unroll slightly for a full forearm stretch."
        ),
    ]
}
