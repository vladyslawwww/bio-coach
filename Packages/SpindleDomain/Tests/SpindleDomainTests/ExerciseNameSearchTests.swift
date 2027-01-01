import SpindleDomain
import Testing

@Suite("Exercise names people use")
struct ExerciseNameSearchTests {
    @Test("The expected exercise comes first", arguments: [
        ("bench", "flat_bb_bench"),
        ("RDL", "romanian_deadlift"),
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
        #expect(ExerciseCatalog.search(query: " ").count == ExerciseCatalog.all.count)
    }

    @Test("New names do not change what a stored set means")
    func storedIdentity() {
        #expect(ExerciseCatalog.match(name: "Przysiad ze sztangą") == nil)
        #expect(ExerciseCatalog.match(name: "RDL") == nil)
    }
}
