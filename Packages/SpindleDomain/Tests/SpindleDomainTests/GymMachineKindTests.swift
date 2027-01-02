import SpindleDomain
import Testing

@Suite("Gym machine kinds and exercises")
struct GymMachineKindTests {
    @Test("A placard names its machine in English, Polish or Ukrainian", arguments: [
        (["TECHNOGYM", "Chest Press"], "Chest Press"),
        (["Lat", "Pulldown", "Max 120 kg"], "Lat Pulldown"),
        (["Wyciąg górny"], "Lat Pulldown"),
        (["Uginanie nóg leżąc"], "Lying Leg Curl"),
        (["Жим ногами"], "Leg Press"),
        (["LEG PRESS", "Жим ногами"], "Leg Press"),
        (["LYING LEG CURL"], "Lying Leg Curl"),
        (["Leg Extensoin"], "Leg Extension"),
        (["Smith Machine"], "Smith Machine"),
        (["CABLE STATION", "Cable Lateral Raise"], "Cable Station"),
        (["SMITH MACHINE", "Squat", "Shoulder Press", "Calf Raise"], "Smith Machine"),
        (["Technogym Selection Pro", "Leg Curl Machine 2", "Adjust the seat before use"], "Leg Curl"),
        (["Lying", "Leg Curl"], "Lying Leg Curl"),
        (["LEG CURL", "LYING"], "Lying Leg Curl"),
        (["LEG CURL", "PRONE"], "Lying Leg Curl"),
        (["CALF RAISE", "SEATED"], "Seated Calf Raise"),
        (["Uginanie nóg", "siedząc"], "Seated Leg Curl"),
        (["LAT PULL DOWN"], "Lat Pulldown"),
        (["LAT PULL-DOWN", "Latissimus dorsi", "Biceps"], "Lat Pulldown"),
        (["LEG EXTENSION", "START", "FINISH", "Quadriceps"], "Leg Extension"),
        (["LEG EXTENSION", "SEATED"], "Leg Extension"),
        (["BACK EXTENSION", "Lower Back", "Gluteus maximus"], "Back Extension"),
        (["CHEST PRESS", "Muscles trained", "Chest", "Triceps"], "Chest Press"),
        (["CHEST PRESS", "ISO-LATERAL"], "Chest Press"),
        (["45° BACK EXTENSION"], "Back Extension"),
        (["PLATE-LOADED LEG PRESS"], "Leg Press"),
        (["HIP ABDUCTION / ADDUCTION 2-in-1"], "Hip Abduction and Adduction"),
        (["REAR DELT", "Posterior Deltoid"], "Rear Delt Fly"),
        (["Жим від грудей", "Грудні м'язи", "Трицепс"], "Chest Press"),
        (["TECHNOGYM", "ABDOMINAL", "Adjust seat height"], "Abdominal Crunch"),
        (["Prostowanie nóg", "Ustaw wysokość oparcia"], "Leg Extension"),
        (["Prostowanie nóg", "Przed użyciem wyreguluj siedzisko"], "Leg Extension"),
        (["LOW ROW", "ISO-LATERAL"], "Iso-Lateral Low Row"),
        (["LOW", "ROW", "ISO-LATERAL"], "Iso-Lateral Low Row"),
        (["CHEST PRESS", "Lower the weight slowly until your elbows reach 90 degrees"], "Chest Press"),
        (["ISO-LATERAL BENCH PRESS", "Pectorals", "Triceps"], "Chest Press"),
        (["Chest Press", "Pectoral"], "Chest Press"),
        (["ABDOMINAL"], "Abdominal Crunch"),
        (["HIP ADDUCTION"], "Hip Adduction"),
        (["HIP ABDUCTION"], "Hip Abduction"),
        (["Hip Abduction", "Hip Adduction"], "Hip Abduction and Adduction"),
        (["SEATED CALF RAISE"], "Seated Calf Raise"),
        (["Rear Delt / Pec Fly"], "Pec Fly and Rear Delt"),
        (["45° LEG PRESS"], "Leg Press"),
        (["LEG PRESS", "45 degree"], "Leg Press"),
        (["LEG PRESS", "PL-204"], "Leg Press"),
        (["PLX-204", "LEG PRESS"], "Leg Press"),
        (["ISO-LATERAL LOW ROW"], "Iso-Lateral Low Row"),
        (["Hammer Strength", "Iso-Lateral", "Low Row"], "Iso-Lateral Low Row"),
        (["Wyciskanie", "na klatkę"], "Chest Press"),
        (["T-BAR", "ROW"], "T-Bar Row"),
        (["CHEST PRESS", "Press the handles forward"], "Chest Press"),
        (["ABDOMINAL", "CRUNCH", "Adjust seat height"], "Abdominal Crunch"),
    ])
    func placards(lines: [String], expected: String) {
        #expect(GymMachineKind.titled(in: lines)?.name == expected)
    }

    @Test("Text without a machine name gives nothing", arguments: [
        ["Please wipe the bench after use"], ["Max 120 kg"], [], ["Press"],
        ["Warning: Do not press on the leg pad."], ["Return the plates to the leg press"],
        ["Chest Press", "Shoulder Press"],
        ["Leg Press", "Quadriceps", "Leg Extension"],
        // The title is not a machine we know. What follows it is not the title.
        ["TORSO ROTATION", "Abdominals"], ["POWER RACK", "Overhead Press"], ["Pectorals", "Triceps"],
        ["PLATE-LOADED LOW ROW"], ["Prostowanie nóg 2w1"], ["Розгинання ніг 2 в 1"], ["Rozpiętki 2 w 1"],
        ["Метелик 2в1"], ["Wyciąg górny 2w1"], ["SELECTORIZED LEG PRESS"], ["90° LEG PRESS"],
        ["LOWER", "BACK", "Pectorals"], ["30° CHEST PRESS"], ["CHEST PRESS 30°"],
        // One letter from both opposites.
        ["HIP ADUCTION"], ["HIP AODUCTION"],
        // "Seated press" is a chest or a shoulder press.
        ["Rozpiętki", "Odwrotny", "butterfly"],
        ["Wyciskanie siedząc", "na barki"], ["Wyciskanie siedząc"],
    ])
    func unknown(lines: [String]) {
        #expect(GymMachineKind.titled(in: lines) == nil)
    }

    @Test("A variant below the name is not taken for the plain machine", arguments: [
        // Two words can name another machine, so they are no instruction.
        ["Chest Press", "Push handles"],
        ["LEG PRESS", "SEATED"], ["LEG PRESS", "HORIZONTAL"], ["CHEST PRESS", "DECLINE"],
        ["ЖИМ НОГАМИ", "ГОРИЗОНТАЛЬНИЙ"], ["Rear Delt", "Row"],
        ["Rozpiętki", "odwrotne"], ["Гіперекстензія", "зворотна"],
        ["Rozpiętki", "na tył barków"], ["Метелик", "задня дельта"],
        ["LEG PRESS", "PL-204", "SEATED"],
        ["LEG", "PRESS", "SEATED"], ["CHEST", "PRESS", "DECLINE"], ["Rear", "Delt", "Row"],
        // Any word that is not accounted for, in any form and on any short line.
        ["Rozpiętki", "odwrócone"], ["Метелик", "на задню дельту"], ["Гіперекстензія", "зворотня"],
        ["Wyciskanie skos", "w dół"], ["Жим під кутом", "вниз"], ["Жим під кутом", "вниз головою"],
        ["Wyciskanie na klatkę", "głową w dół"], ["Wyciskanie na klatkę", "ławka skośna"],
        ["Жим від грудей", "вниз головою"], ["Жим від грудей", "на похилій лаві"],
        ["CALF RAISE", "DONKEY"], ["Wspięcia na palce", "ośle"], ["Uginanie nóg", "klęcząc"],
        ["Згинання ніг", "на колінах"], ["SEATED ROW", "CABLE"], ["CHEST PRESS", "Triceps", "DECLINE"],
        ["Prostowanie ramion", "nad głową"], ["Розгинання рук", "над головою"], ["CHEST PRESS", "30°"],
        ["CHEST PRESS", "Extra deep decline angle"], ["CHEST PRESS", "Adjust bench angle 30 degrees"],
        // Long lines, and what is left out of a title.
        ["LAT PULLDOWN", "Тяга верхнього та нижнього блоку"],
        ["LEG EXTENSION", "Розгинання та згинання ніг сидячи"],
        ["LEG EXTENSION", "Prostowanie oraz uginanie nóg siedząc"],
        ["LEG EXTENSION", "Seated Leg Extension / Seated Leg Curl"],
        ["LAT PULLDOWN", "Lat Pulldown / Seated Low Row"],
        ["CHEST PRESS", "Жим від грудей під кутом вниз"],
        ["CHEST PRESS", "Wyciskanie na klatkę piersiową głową w dół"],
        ["PEC DECK", "Розведення рук на задню дельту сидячи"],
        ["PEC DECK", "Rozpiętki odwrotne na tył barków siedząc"],
        ["LEG PRESS", "Горизонтальний жим ногами в положенні сидячи"],
        ["LOW ROW", "PLATE LOADED"],
        ["LEG PRESS", "SELECTORIZED"],
        ["LEG EXTENSION", "2-in-1"],
        ["HIP ABDUCTION", "2-in-1"],
        ["CHEST PRESS", "3-in-1"],
        ["TRICEPS EXTENSION", "CABLE PUSH DOWN"],
        ["CHEST PRESS", "Select flat or incline"],
        ["CHEST PRESS", "SKOŚNE OPARCIE"],
        ["LEG PRESS", "ГОРИЗОНТАЛЬНЕ СИДІННЯ"],
        ["CHEST PRESS", "30 deg"],
        ["CHEST PRESS", "30 st."],
        ["CHEST PRESS", "30 гр."],
        ["LEG PRESS", "90°"],
        // A second station.
        ["BACK EXTENSION", "ABDOMINAL"], ["ABDOMINAL CRUNCH", "LOWER BACK"], ["ARM CURL", "TRICEPS"],
        ["Тяга верхнього блоку", "та нижнього"], ["LEG CURL", "QUADRICEPS"], ["LEG PRESS", "CALF RAISE"],
        ["Wypychanie nogami", "poziome"], ["Жим від грудей", "під кутом"], ["Жим ногами", "горизонтальна"],
    ])
    func unknownVariant(lines: [String]) {
        #expect(GymMachineKind.titled(in: lines) == nil)
        #expect(GymMachineKind.titled(in: Array(lines.dropLast())) != nil)
    }

    @Test("The maker is read separately from the kind")
    func maker() {
        #expect(GymMachineKind.maker(in: ["LIFE FITNESS", "Leg Press"]) == "Life Fitness")
        #expect(GymMachineKind.maker(in: ["Leg Press"]) == nil)
    }

    @Test("Every kind is found by its own name and suggests exercises", arguments: [
        "Chest Press", "Incline Press", "Shoulder Press", "Pec Deck", "Lateral Raise", "Smith Machine",
        "Cable Station", "Assisted Dip and Chin", "Lat Pulldown", "Seated Row", "Low Row",
        "Iso-Lateral Low Row",
        "T-Bar Row",
        "Preacher Curl", "Triceps Extension", "Leg Press", "Hack Squat", "Pendulum Squat", "Belt Squat",
        "Leg Extension", "Leg Curl", "Standing Calf Raise", "Seated Leg Curl", "Lying Leg Curl", "Hip Thrust",
        "Glute Kickback",
        "Hip Abduction and Adduction", "Hip Abduction", "Hip Adduction", "Calf Raise", "Seated Calf Raise",
        "Rear Delt Fly", "Pec Fly and Rear Delt", "Abdominal Crunch", "Back Extension",
    ])
    func suggestions(name: String) throws {
        let kind = try #require(GymMachineKind.named(name))
        #expect(kind.name == name)
        #expect(GymMachineKind.titled(in: [name]) == kind)
        let known = Set(ExerciseCatalog.all.map(\.name)).union(outsideCatalog)
        #expect(!kind.exerciseNames.isEmpty)
        #expect(kind.exerciseNames.allSatisfy(known.contains), "\(kind.exerciseNames)")
    }

    @Test("A machine for one movement suggests only that movement", arguments: [
        ("HIP ADDUCTION", ["Hip Adduction"]),
        ("HIP ABDUCTION", ["Hip Abduction"]),
        ("SEATED CALF RAISE", ["Seated Calf Raise"]),
        ("REAR DELT", ["Reverse Pec Deck"]),
    ])
    func onlyItsExercises(placard: String, exercises: [String]) {
        #expect(GymMachineKind.titled(in: [placard])?.exerciseNames == exercises)
    }

    @Test("A name that fits two machines leaves the exercise to the user")
    func oneOfSeveral() {
        #expect(GymMachineKind.titled(in: ["LEG CURL"])?.isOneOfSeveral == true)
        #expect(GymMachineKind.named("Calf raise")?.isOneOfSeveral == true)
        #expect(GymMachineKind.named("Lying leg curl")?.isOneOfSeveral == false)
    }

    @Test("A name the user typed may say more than the kind")
    func typedName() {
        #expect(GymMachineKind.named("Old leg press by the door")?.name == "Leg Press")
        #expect(GymMachineKind.named("Press for legs") == nil)
    }

    @Test("An exercise of unknown movement still finds the same exercise on another machine")
    func swapsWithoutMovement() {
        let smiths = ["a", "b"].map {
            GymMachineProfile(
                id: $0,
                name: "Smith \($0)",
                exerciseName: "Smith Machine Incline Press",
                otherExerciseNames: ["Smith Machine Squat"],
                movementGroup: .push
            )
        }
        let gym = TrainingVenueProfile(id: "gym", name: "Gym", machines: smiths + [station])
        let options = gym.substitutions(
            movement: nil, exercise: "Smith Machine Squat", excludingMachineID: "a", library: []
        )
        #expect(options.machines.map(\.machine.id) == ["b"])
        #expect(options.machines.map(\.exercise.name) == ["Smith Machine Squat"])
    }

    /// Machine exercises the catalog does not describe yet. Listed here so a misspelled catalog name still
    /// fails.
    private let outsideCatalog = [
        "Machine Incline Press", "Smith Machine Bench Press", "Smith Machine Squat",
        "Smith Machine Shoulder Press", "Smith Machine Row", "Smith Machine Calf Raise", "Assisted Pull-Up",
        "Assisted Dip", "Belt Squat", "Machine Hip Thrust", "Machine Tricep Extension",
        "Machine Glute Kickback", "Back Extension", "Hip Abduction", "Hip Adduction", "Machine Crunch",
        "Seated Calf Raise",
    ]

    private let station = GymMachineProfile(
        id: "cable",
        name: "Cable Station",
        exerciseName: "Cable Face Pull",
        otherExerciseNames: [" Cable Tricep Pushdown ", "cable face pull", "", "Cable Tricep Pushdown"],
        movementGroup: .pull
    )

    @Test("A machine lists its main exercise first and each other exercise once")
    func exercises() {
        #expect(station.exercises.map(\.name) == ["Cable Face Pull", "Cable Tricep Pushdown"])
        #expect(station.exercise(id: nil, named: "cable tricep pushdown")?.name == "Cable Tricep Pushdown")
        #expect(station.exercise(id: nil, named: "Leg Press") == nil)
    }

    @Test("Sets logged at a machine share the catalog's exercise identity")
    func catalogIdentity() {
        let ids = station.exercises.map(\.id)
        #expect(ids.compactMap { ExerciseCatalog.find(id: $0)?.name } == station.exercises.map(\.name))
    }

    @Test("A machine that allows the same exercise is offered across movement groups, with that exercise")
    func rankingUsesOtherExercises() {
        let press = GymMachineProfile(
            id: "press", name: "Press", exerciseName: "Machine Chest Press", movementGroup: .push
        )
        let row = GymMachineProfile(
            id: "row", name: "Row", exerciseName: "Machine Row", movementGroup: .pull
        )
        let ranked = GymMachineAlternativeRanker.rank(
            machines: [press, row, station],
            exerciseName: "Cable Tricep Pushdown",
            movementGroup: .push,
            excluding: nil
        )
        #expect(ranked.map(\.machine.id) == ["cable", "press"])
        #expect(ranked.map(\.exercise.name) == ["Cable Tricep Pushdown", "Machine Chest Press"])
    }
}
