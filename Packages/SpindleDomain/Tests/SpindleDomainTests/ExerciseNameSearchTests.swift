import SpindleDomain
import Testing

@Suite("Exercise names people use")
struct ExerciseNameSearchTests {
    @Test("The expected exercise comes first", arguments: [
        ("bench", "flat_bb_bench"),
        ("RDL", "romanian_deadlift"),
        ("DB RDL", "db_rdl"),
        ("Dumbbell RDL", "db_rdl"),
        ("RDL z hantlami", "db_rdl"),
        ("dumbbell shoulder press", "seated_db_ohp"),
        ("BB bench press", "flat_bb_bench"),
        ("barbell bench", "flat_bb_bench"),
        ("wyciskanie hantli na ławce skośnej dodatniej", "incline_db_press"),
        ("wyciskanie hantli na ławce skośnej", "incline_db_press"),
        ("lat pulldown", "lat_pulldown"),
        ("squat", "back_squat"),
        ("OHP", "seated_db_ohp"),
        ("wyciskanie sztangi leżąc", "flat_bb_bench"),
        ("wyciskanie sztangi lezac", "flat_bb_bench"),
        ("przysiad", "back_squat"),
        ("martwy ciąg", "romanian_deadlift"),
        ("wyciąg górny", "lat_pulldown"),
        ("podciaganie", "pull_up"),
        ("жим лежачи", "flat_bb_bench"),
        ("присідання", "back_squat"),
        ("підтягування", "pull_up"),
        ("тяга верхнього блоку", "lat_pulldown"),
        ("румунська тяга", "romanian_deadlift"),
        ("жим ногами", "leg_press"),
    ])
    func firstResult(query: String, id: String) {
        #expect(ExerciseCatalog.search(query: query).first?.id == id)
    }

    @Test("Small typos and other word endings still match", arguments: [
        ("becnh press", "flat_bb_bench"),
        ("romainan deadlift", "romanian_deadlift"),
        ("przysiadu ze sztanga", "back_squat"),
        ("wyciskania sztanga lezac", "flat_bb_bench"),
        ("Рзогинання ніг", "leg_extension"),
        ("RLD", "romanian_deadlift"),
        ("OPH", "seated_db_ohp"),
        ("przysiady wahadłowe", "pendulum_squat"),
        ("маятникові присідання", "pendulum_squat"),
        ("pressure", nil),
        ("pulley", nil),
        ("military press", nil),
        ("glute bridge", nil),
        ("лат пулдаун", nil),
        ("qwerty", nil),
        ("bench helicopter", nil),
    ])
    func looseWords(query: String, id: String?) {
        #expect(ExerciseCatalog.search(query: query).first?.id == id)
    }

    @Test("Every catalog exercise comes first for its own name")
    func ownNames() {
        for exercise in ExerciseCatalog.all {
            #expect(ExerciseCatalog.search(query: exercise.name).first?.id == exercise.id)
        }
    }

    @Test("Muscle and equipment words still find exercises, after names")
    func muscleAndEquipment() {
        #expect(!ExerciseCatalog.search(query: "chest").isEmpty)
        let filtered = ExerciseCatalog.search(query: "жим", muscle: .quads)
        #expect(filtered.map(\.id) == ["leg_press"])
        let barbell = ExerciseCatalog.search(query: "sztanga", muscle: .chest) { $0.equipment == .barbell }
        #expect(barbell.contains { $0.id == "flat_bb_bench" })
        #expect(ExerciseCatalog.search(query: " ").count == ExerciseCatalog.all.count)
    }

    @Test("A typo is matched among the exercises the filter allows")
    func typoWithinFilter() {
        let dumbbells = ExerciseCatalog.search(query: "sied") {
            TrainingExerciseCategory(equipment: $0.equipment) == .freeWeight
        }
        #expect(dumbbells.first?.id == "db_lateral_raise")
    }

    @Test("A short word is not taken for another one letter away")
    func shortWords() {
        #expect(!ExerciseCatalog.search(query: "hack").contains { $0.id == "back_squat" })
    }

    @Test("An equipment word lists everything for it, best exercises first")
    func equipmentOrder() {
        let machines = ExerciseCatalog.search(query: "machine")
        #expect(machines.prefix(12).contains { $0.id == "pendulum_squat" })
        #expect(machines.map(\.stimulusToFatigueRatio) == machines.map(\.stimulusToFatigueRatio)
            .sorted(by: >))
    }

    @Test("Full names are told apart from parts of names")
    func knownNames() {
        #expect(ExerciseCatalog.knowsName("RDL"))
        #expect(ExerciseCatalog.knowsName("присідання"))
        #expect(!ExerciseCatalog.knowsName("barbell"))
        #expect(!ExerciseCatalog.knowsName(""))
    }

    @Test("New names do not change what a stored set means")
    func storedIdentity() {
        #expect(ExerciseCatalog.match(name: "Przysiad ze sztangą") == nil)
        #expect(ExerciseCatalog.match(name: "RDL") == nil)
    }
}
