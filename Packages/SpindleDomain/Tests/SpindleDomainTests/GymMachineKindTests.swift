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
        (["LYING LEG CURL"], "Lying Leg Curl"),
        (["Leg Extensoin"], "Leg Extension"),
        (["Smith Machine"], "Smith Machine"),
    ])
    func placards(lines: [String], expected: String) {
        #expect(GymMachineKind.named(in: lines)?.name == expected)
    }

    @Test("Text without a machine name gives nothing", arguments: [
        ["Please wipe the bench after use"], ["Max 120 kg"], [], ["Press"],
    ])
    func unknown(lines: [String]) {
        #expect(GymMachineKind.named(in: lines) == nil)
    }

    @Test("The maker is read separately from the kind")
    func maker() {
        #expect(GymMachineKind.maker(in: ["LIFE FITNESS", "Leg Press"]) == "Life Fitness")
        #expect(GymMachineKind.maker(in: ["Leg Press"]) == nil)
    }

    @Test("Every kind is found by its own name and suggests exercises", arguments: [
        "Chest Press", "Incline Press", "Shoulder Press", "Pec Deck", "Lateral Raise", "Smith Machine",
        "Cable Station", "Assisted Dip and Chin", "Lat Pulldown", "Seated Row", "Low Row", "T-Bar Row",
        "Preacher Curl", "Triceps Extension", "Leg Press", "Hack Squat", "Pendulum Squat", "Belt Squat",
        "Leg Extension", "Seated Leg Curl", "Lying Leg Curl", "Hip Thrust", "Glute Kickback",
        "Hip Abduction and Adduction", "Calf Raise", "Abdominal Crunch", "Back Extension",
    ])
    func suggestions(name: String) throws {
        let kind = try #require(GymMachineKind.named(in: [name]))
        #expect(kind.name == name)
        let known = Set(ExerciseCatalog.all.map(\.name)).union(outsideCatalog)
        #expect(!kind.exerciseNames.isEmpty)
        #expect(kind.exerciseNames.allSatisfy(known.contains), "\(kind.exerciseNames)")
    }

    /// Machine exercises the catalog does not describe yet. Listed here so a misspelled catalog name still
    /// fails.
    private let outsideCatalog = [
        "Machine Incline Press", "Smith Machine Bench Press", "Smith Machine Squat",
        "Smith Machine Shoulder Press", "Smith Machine Row", "Smith Machine Calf Raise", "Assisted Pull-Up",
        "Assisted Dip", "Belt Squat", "Machine Hip Thrust", "Machine Tricep Extension",
        "Machine Glute Kickback", "Back Extension", "Hip Abduction", "Hip Adduction", "Machine Crunch",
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
