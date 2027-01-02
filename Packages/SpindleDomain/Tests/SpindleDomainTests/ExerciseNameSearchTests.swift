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
        ("RDLs", "romanian_deadlift"),
        ("pull ups", "pull_up"),
        ("pull-ups", "pull_up"),
        ("chin ups", "pull_up"),
        ("t bar rows", "tbar_chest_row"),
        // Words from two names of one exercise.
        ("wyciskanie sztangi na ławce płaskiej", "flat_bb_bench"),
        ("жим штанги на горизонтальній лаві", "flat_bb_bench"),
        ("wznosy hantli bokiem", "db_lateral_raise"),
        ("uginanie nóg na maszynie", "seated_leg_curl"),
        ("розгинання ніг у тренажері", "leg_extension"),
        ("przysiad ze sztangą na plecach", "back_squat"),
        ("підтягування на турніку", "pull_up"),
        ("OPH", "seated_db_ohp"),
        // Two letters missing from a word of eight.
        ("dedlif", "romanian_deadlift"),
        // Another ending on a stem of four letters.
        ("жим на плечам у тренажері", "machine_shoulder_press"),
        // "Т" is a word of its own and also the start of "тяга".
        ("т тяга", "tbar_chest_row"),
        ("przysiady wahadłowe", "pendulum_squat"),
        ("маятникові присідання", "pendulum_squat"),
        // Opposite movements are two letters apart.
        ("розведення рук у тренажері", "reverse_pec_deck"),
        ("розведенням рук у тренажері", "reverse_pec_deck"),
        ("зведення рук у тренажері", "pec_deck_fly"),
        ("згинання рук на блоці", "bayesian_cable_curl"),
        ("розгинання рук на блоці", "cable_tricep_pushdown"),
        ("розгинання рук зі штангою", "ez_skullcrusher"),
        ("згинання рук зі штангою", "ez_bar_curl"),
        ("згинання рук над головою", nil),
        ("розгинання ніг лежачи", nil),
        ("розгинань ніг лежачи", nil),
        ("згинання ніг лежачи", "lying_leg_curl"),
        // Inflected Ukrainian and Polish plurals and cases, plus Ukrainian "зі".
        ("жим гантелями під кутом", "incline_db_press"),
        ("жим гантелями сидячи", "seated_db_ohp"),
        ("підйом гантелями на біцепс", "incline_db_curl"),
        ("wiosłowanie sztangami", "barbell_bent_row"),
        ("przysiad ze sztangami", "back_squat"),
        ("присідань", "back_squat"),
        ("тяга зі штангою", "barbell_bent_row"),
        ("cable flies", "cable_chest_fly"),
        ("hip adduction", nil),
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

    @Test("Two letters are enough to start a word, and plurals of short words are found")
    func shortStarts() {
        #expect(ExerciseCatalog.search(query: "pu").contains { $0.id == "pull_up" })
        #expect(ExerciseCatalog.search(query: "flyes").first?.name.contains("Fly") == true)
        #expect(ExerciseCatalog.search(query: "flies").first?.name.contains("Fly") == true)
        #expect(ExerciseCatalog.search(query: "жим зі штангою").contains { $0.id == "flat_bb_bench" })
    }

    @Test("A short word is not taken for another one letter away")
    func shortWords() {
        #expect(!ExerciseCatalog.search(query: "hack").contains { $0.id == "back_squat" })
    }

    @Test("A word of one name is never read as a typo of another")
    func namesAreNotTypos() {
        let words = [
            "згинання",
            "розгинання",
            "зведення",
            "розведення",
            "підйом",
            "махи",
            "uginanie",
            "unoszenie",
        ]
        for word in words {
            let found = ExerciseCatalog.search(query: word)
            #expect(!found.isEmpty)
            let others = words.filter { $0 != word }
            for other in others {
                #expect(Set(found.map(\.id)) != Set(ExerciseCatalog.search(query: other).map(\.id)))
            }
        }
    }

    @Test("Plural rows are found", arguments: ["rows", "cable rows", "dumbbell rows"])
    func rows(query: String) throws {
        let first = try #require(ExerciseCatalog.search(query: query).first)
        #expect(first.name.contains("Row"))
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
