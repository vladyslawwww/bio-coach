extension GymMachineKind {
    /// Words for the muscles this machine trains. Another muscle below its name may be a second station, as
    /// "Abdominal" is below "Back Extension".
    var trainedMuscles: Set<String> {
        Self.musclesByName[name, default: []].reduce(into: []) { $0.formUnion($1.words) }
    }

    /// Body areas that also name machines, such as "shoulders", are left out.
    private enum Muscle {
        case chest, deltoids, rearDeltoids, triceps, biceps, back, lowerBack, abdominals
        case quadriceps, hamstrings, glutes, calves, adductors, abductors

        var words: Set<String> {
            Self.vocabulary[self, default: []]
        }

        private static let vocabulary: [Self: Set<String>] = [
            .chest: GymMachineKind.vocabulary(
                "pectoral pectorals pectoralis major pecs chest klatka klatki",
                "piersiowa piersiowej piersiowe груди грудні"
            ),
            .deltoids: GymMachineKind
                .vocabulary("deltoid deltoids delts anterior naramienne дельти дельтоподібні"),
            .rearDeltoids: GymMachineKind
                .vocabulary("posterior rear deltoid deltoids delts tylne задні дельти"),
            .triceps: GymMachineKind.vocabulary("triceps tricep brachii tricepsy трицепс трицепси"),
            .biceps: GymMachineKind
                .vocabulary("biceps bicep brachii brachialis forearms bicepsy біцепс біцепси"),
            .back: GymMachineKind.vocabulary(
                "back latissimus dorsi lats lat trapezius traps rhomboids rhomboid plecy grzbiet najszerszy",
                "grzbietu спина спини наиширші трапеція"
            ),
            .lowerBack: GymMachineKind
                .vocabulary("lower back erector erectors spinae lumbar ledzwie поперек"),
            .abdominals: GymMachineKind.vocabulary(
                "abdominal abdominals abs rectus abdominis obliques core brzuch brzucha прес преса"
            ),
            .quadriceps: GymMachineKind.vocabulary(
                "quadriceps quads quad rectus femoris czworoglowe czworoglowy uda квадрицепс квадрицепси"
            ),
            .hamstrings: GymMachineKind.vocabulary(
                "hamstring hamstrings biceps femoris dwuglowe dwuglowy uda біцепс стегна"
            ),
            .glutes: GymMachineKind.vocabulary(
                "glute glutes gluteus gluteals maximus medius posladki posladkowe сідниці сідничні"
            ),
            .calves: GymMachineKind.vocabulary("calf calves gastrocnemius soleus lydki литки литкові"),
            .adductors: GymMachineKind.vocabulary("adductor adductors przywodziciele привідні"),
            .abductors: GymMachineKind.vocabulary("abductor abductors odwodziciele відвідні"),
        ]
    }

    private static let musclesByName: [String: [Muscle]] = [
        "Chest Press": [.chest, .deltoids, .triceps],
        "Incline Press": [.chest, .deltoids, .triceps],
        "Shoulder Press": [.deltoids, .triceps],
        "Pec Deck": [.chest],
        "Rear Delt Fly": [.rearDeltoids, .deltoids, .back],
        "Pec Fly and Rear Delt": [.rearDeltoids, .chest, .deltoids, .back],
        "Lateral Raise": [.deltoids],
        "Assisted Dip and Chin": [.chest, .triceps, .biceps, .back],
        "Lat Pulldown": [.back, .biceps],
        "Seated Row": [.rearDeltoids, .back, .biceps],
        "Low Row": [.rearDeltoids, .back, .biceps],
        "Iso-Lateral Low Row": [.rearDeltoids, .back, .biceps],
        "T-Bar Row": [.rearDeltoids, .back, .biceps],
        "Preacher Curl": [.biceps],
        "Triceps Extension": [.triceps],
        "Leg Press": [.quadriceps, .hamstrings, .glutes, .calves],
        "Hack Squat": [.quadriceps, .hamstrings, .glutes],
        "Pendulum Squat": [.quadriceps, .hamstrings, .glutes],
        "Belt Squat": [.quadriceps, .hamstrings, .glutes],
        "Leg Extension": [.quadriceps],
        "Leg Curl": [.hamstrings],
        "Seated Leg Curl": [.hamstrings],
        "Lying Leg Curl": [.hamstrings],
        "Hip Thrust": [.glutes, .hamstrings],
        "Glute Kickback": [.glutes, .hamstrings],
        "Hip Abduction and Adduction": [.adductors, .abductors, .glutes],
        "Hip Abduction": [.abductors, .glutes],
        "Hip Adduction": [.adductors],
        "Calf Raise": [.calves],
        "Standing Calf Raise": [.calves],
        "Seated Calf Raise": [.calves],
        "Abdominal Crunch": [.abdominals],
        "Back Extension": [.lowerBack, .glutes, .hamstrings],
    ]
}
