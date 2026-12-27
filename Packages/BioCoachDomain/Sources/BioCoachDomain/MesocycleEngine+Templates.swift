import Foundation

extension MesocycleEngine {
    struct SlotSpec {
        let exerciseID: String
        let baseSets: Int
        let priority: Int
        let technique: SetTechnique

        init(_ exerciseID: String, sets: Int = 3, priority: Int = 2, technique: SetTechnique = .straight) {
            self.exerciseID = exerciseID
            baseSets = sets
            self.priority = priority
            self.technique = technique
        }
    }

    struct DayBlueprint {
        let title: String
        let exercises: [SlotSpec]
    }

    static func makeSlot(
        dayIndex: Int,
        slotIndex: Int,
        spec: SlotSpec,
        focusSet: Set<MuscleGroup>,
        targetRIR: Int
    ) -> PlannedExerciseSlot {
        let def = ExerciseCatalog.find(id: spec.exerciseID) ?? ExerciseCatalog.all[0]
        let focusBonus = focusSet.contains(def.primaryMuscle) ? 1 : 0
        return PlannedExerciseSlot(
            id: "d\(dayIndex + 1)-s\(slotIndex + 1)-\(def.id)",
            exerciseID: def.id,
            exerciseName: def.name,
            primaryMuscle: def.primaryMuscle,
            targetSets: min(spec.baseSets + focusBonus, 5),
            minReps: def.minReps,
            maxReps: def.maxReps,
            targetRIR: targetRIR,
            priority: spec.priority,
            preferredTechnique: spec.technique
        )
    }

    static func dayBlueprints(for template: MesocycleSplitTemplate) -> [DayBlueprint] {
        switch template {
        case .fullBody3x: fullBodyBlueprints
        case .upperLower4x: upperLowerBlueprints
        case .upperLowerArms5x: upperLowerArmsBlueprints
        case .pushPullLegs6x: pushPullLegsBlueprints
        case .adhdMVS3x: adhdMVSBlueprints
        }
    }

    private static let fullBodyBlueprints: [DayBlueprint] = [
        DayBlueprint(title: "Full Body A", exercises: [
            SlotSpec("hack_squat", sets: 3, priority: 1),
            SlotSpec("incline_db_press", sets: 3, priority: 1),
            SlotSpec("lat_pulldown", sets: 3, priority: 1),
            SlotSpec("cable_lateral_raise", sets: 3, priority: 2),
            SlotSpec("incline_db_curl", sets: 2, priority: 3),
        ]),
        DayBlueprint(title: "Full Body B", exercises: [
            SlotSpec("romanian_deadlift", sets: 3, priority: 1),
            SlotSpec("machine_chest_press", sets: 3, priority: 1),
            SlotSpec("chest_supported_row", sets: 3, priority: 1),
            SlotSpec("overhead_cable_tricep", sets: 3, priority: 2),
            SlotSpec("standing_calf_raise", sets: 3, priority: 3),
        ]),
        DayBlueprint(title: "Full Body C", exercises: [
            SlotSpec("leg_press", sets: 3, priority: 1),
            SlotSpec("seated_leg_curl", sets: 3, priority: 1),
            SlotSpec("seated_db_ohp", sets: 3, priority: 1),
            SlotSpec("single_arm_cable_lat_row", sets: 3, priority: 2),
            SlotSpec("cable_crunch", sets: 2, priority: 3),
        ]),
    ]

    private static let upperLowerBlueprints: [DayBlueprint] = [
        DayBlueprint(title: "Upper A (Push Focus)", exercises: [
            SlotSpec("incline_db_press", sets: 3, priority: 1),
            SlotSpec("chest_supported_row", sets: 3, priority: 1),
            SlotSpec("cable_chest_fly", sets: 2, priority: 2),
            SlotSpec("cable_lateral_raise", sets: 3, priority: 2),
            SlotSpec("overhead_cable_tricep", sets: 3, priority: 3),
        ]),
        DayBlueprint(title: "Lower A (Quad Focus)", exercises: [
            SlotSpec("hack_squat", sets: 3, priority: 1),
            SlotSpec("seated_leg_curl", sets: 3, priority: 1),
            SlotSpec("leg_extension", sets: 3, priority: 2),
            SlotSpec("standing_calf_raise", sets: 3, priority: 2),
            SlotSpec("cable_crunch", sets: 3, priority: 3),
        ]),
        DayBlueprint(title: "Upper B (Pull Focus)", exercises: [
            SlotSpec("lat_pulldown", sets: 3, priority: 1),
            SlotSpec("machine_chest_press", sets: 3, priority: 1),
            SlotSpec("seated_cable_row", sets: 3, priority: 2),
            SlotSpec("reverse_pec_deck", sets: 3, priority: 2),
            SlotSpec("bayesian_cable_curl", sets: 3, priority: 3),
        ]),
        DayBlueprint(title: "Lower B (Posterior Focus)", exercises: [
            SlotSpec("romanian_deadlift", sets: 3, priority: 1),
            SlotSpec("leg_press", sets: 3, priority: 1),
            SlotSpec("hip_thrust", sets: 3, priority: 2),
            SlotSpec("lying_leg_curl", sets: 2, priority: 2),
            SlotSpec("leg_press_calf_raise", sets: 3, priority: 3),
        ]),
    ]

    private static let upperLowerArmsBlueprints: [DayBlueprint] = upperLowerBlueprints + [
        DayBlueprint(title: "Arms & Delts Specialization", exercises: [
            SlotSpec("cable_lateral_raise", sets: 4, priority: 1, technique: .myoRep),
            SlotSpec("bayesian_cable_curl", sets: 3, priority: 1),
            SlotSpec("overhead_cable_tricep", sets: 3, priority: 1),
            SlotSpec("reverse_pec_deck", sets: 3, priority: 2),
            SlotSpec("hammer_curl", sets: 2, priority: 3),
        ]),
    ]

    private static let pushPullLegsBlueprints: [DayBlueprint] = [
        DayBlueprint(title: "Push A", exercises: [
            SlotSpec("incline_db_press", sets: 3, priority: 1),
            SlotSpec("machine_shoulder_press", sets: 3, priority: 1),
            SlotSpec("cable_chest_fly", sets: 3, priority: 2),
            SlotSpec("cable_lateral_raise", sets: 3, priority: 2),
            SlotSpec("overhead_cable_tricep", sets: 3, priority: 3),
        ]),
        DayBlueprint(title: "Pull A", exercises: [
            SlotSpec("lat_pulldown", sets: 3, priority: 1),
            SlotSpec("chest_supported_row", sets: 3, priority: 1),
            SlotSpec("reverse_pec_deck", sets: 3, priority: 2),
            SlotSpec("bayesian_cable_curl", sets: 3, priority: 2),
            SlotSpec("hammer_curl", sets: 2, priority: 3),
        ]),
        DayBlueprint(title: "Legs A", exercises: [
            SlotSpec("hack_squat", sets: 3, priority: 1),
            SlotSpec("seated_leg_curl", sets: 3, priority: 1),
            SlotSpec("leg_extension", sets: 3, priority: 2),
            SlotSpec("standing_calf_raise", sets: 3, priority: 2),
            SlotSpec("cable_crunch", sets: 3, priority: 3),
        ]),
        DayBlueprint(title: "Push B", exercises: [
            SlotSpec("flat_bb_bench", sets: 3, priority: 1),
            SlotSpec("pec_deck_fly", sets: 3, priority: 1),
            SlotSpec("machine_lateral_raise", sets: 4, priority: 2),
            SlotSpec("cable_tricep_pushdown", sets: 3, priority: 2),
        ]),
        DayBlueprint(title: "Pull B", exercises: [
            SlotSpec("pull_up", sets: 3, priority: 1),
            SlotSpec("seated_cable_row", sets: 3, priority: 1),
            SlotSpec("cable_face_pull", sets: 3, priority: 2),
            SlotSpec("preacher_curl", sets: 3, priority: 2),
        ]),
        DayBlueprint(title: "Legs B", exercises: [
            SlotSpec("romanian_deadlift", sets: 3, priority: 1),
            SlotSpec("leg_press", sets: 3, priority: 1),
            SlotSpec("hip_thrust", sets: 3, priority: 2),
            SlotSpec("leg_press_calf_raise", sets: 3, priority: 2),
        ]),
    ]

    private static let adhdMVSBlueprints: [DayBlueprint] = [
        DayBlueprint(title: "ADHD Momentum A", exercises: [
            SlotSpec("machine_chest_press", sets: 2, priority: 1),
            SlotSpec("lat_pulldown", sets: 2, priority: 1),
            SlotSpec("leg_press", sets: 2, priority: 1),
            SlotSpec("cable_lateral_raise", sets: 2, priority: 2, technique: .myoRep),
        ]),
        DayBlueprint(title: "ADHD Momentum B", exercises: [
            SlotSpec("seated_leg_curl", sets: 2, priority: 1),
            SlotSpec("incline_db_press", sets: 2, priority: 1),
            SlotSpec("chest_supported_row", sets: 2, priority: 1),
            SlotSpec("bayesian_cable_curl", sets: 2, priority: 2, technique: .myoRep),
        ]),
        DayBlueprint(title: "ADHD Momentum C", exercises: [
            SlotSpec("hack_squat", sets: 2, priority: 1),
            SlotSpec("machine_shoulder_press", sets: 2, priority: 1),
            SlotSpec("single_arm_cable_lat_row", sets: 2, priority: 1),
            SlotSpec("overhead_cable_tricep", sets: 2, priority: 2, technique: .myoRep),
        ]),
    ]
}
