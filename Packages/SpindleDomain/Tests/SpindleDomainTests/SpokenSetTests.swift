import SpindleDomain
import Testing

@Suite("Sets said out loud")
struct SpokenSetTests {
    struct Example: Sendable, CustomTestStringConvertible {
        let text: String
        let exercise: String
        let load: Double?
        let reps: Int?
        let rir: Int?

        init(_ text: String, _ exercise: String, _ load: Double?, _ reps: Int?, _ rir: Int? = nil) {
            self.text = text
            self.exercise = exercise
            self.load = load
            self.reps = reps
            self.rir = rir
        }

        var testDescription: String {
            text
        }
    }

    private static let clear: [Example] = [
        Example("bench 80 for 8, two in reserve", "bench", 80, 8, 2),
        Example("Bench press eighty kilos for eight reps", "Bench press", 80, 8),
        Example("squat one hundred and two point five for five", "squat", 102.5, 5),
        Example("RDL 82.5 x 10 RIR 2", "RDL", 82.5, 10, 2),
        Example("80 for 8 2 in reserve", "", 80, 8, 2),
        Example("80 kg, 8 reps, 1 rep in the tank", "", 80, 8, 1),
        Example("8 reps at 80", "", 80, 8),
        Example("bench eight reps at eighty two point five", "bench", 82.5, 8),
        Example("lat pulldown 3 sets of 12 at 55 kg", "lat pulldown", 55, 12),
        Example("pull up bodyweight 9 reps to failure", "pull up", 0, 9, 0),
        Example("bench 100 pounds for 10", "bench", 45.36, 10),
        Example("one arm row 30 kg 12 reps", "one arm row", 30, 12),
        Example("Wyciskanie leżąc osiemdziesiąt na osiem, dwa w zapasie", "Wyciskanie leżąc", 80, 8, 2),
        Example("przysiad sto dwadzieścia kilo pięć powtórzeń", "przysiad", 120, 5),
        Example("przysiad 102,5 kg na 5, zapas 1", "przysiad", 102.5, 5, 1),
        Example("wiosłowanie 60 i pół na 10", "wiosłowanie", 60.5, 10),
        Example("zrobiłem podciąganie 8 razy bez obciążenia do upadku", "podciąganie", 0, 8, 0),
        Example("жим лежачи вісімдесят по вісім, два в запасі", "жим лежачи", 80, 8, 2),
        Example("присідання 100 кг 5 повторень", "присідання", 100, 5),
        Example("станова тяга сто двадцять на п'ять", "станова тяга", 120, 5),
        Example("bench eighty point zero five kilos for eight", "bench", 80.05, 8),
        Example("bench 80 point oh five kg for 8", "bench", 80.05, 8),
        Example("bench 80 point 05 for 8", "bench", 80.05, 8),
        Example("bench eighty point zero for eight", "bench", 80, 8),
        Example("bench eighty two point two five for eight", "bench", 82.25, 8),
        Example("bench eighty one point seventy five for eight", "bench", 81.75, 8),
        Example("bench eighty two point five eight reps", "bench", 82.5, 8),
        Example("bench eighty and a quarter for eight", "bench", 80.25, 8),
        Example("bench eighty and three quarters for eight", "bench", 80.75, 8),
        Example("przysiad osiemdziesiąt przecinek zero pięć na osiem", "przysiad", 80.05, 8),
        Example("przysiad osiemdziesiąt dwa przecinek dwa pięć na osiem", "przysiad", 82.25, 8),
        Example("przysiad osiemdziesiąt i trzy czwarte na osiem", "przysiad", 80.75, 8),
        Example("присідання вісімдесят кома нуль п'ять по вісім", "присідання", 80.05, 8),
        Example("присідання вісімдесят з чвертю по вісім", "присідання", 80.25, 8),
        // As Apple's recognizer wrote spoken clips.
        Example("Press 80 for 8.", "Press", 80, 8),
        Example("Blackpool down 62.5 kilos, 10 reps, 2, and reserve.", "Blackpool down", 62.5, 10, 2),
        Example("Pull up body weight 9 reps to failure.", "Pull up", 0, 9, 0),
        Example("Incline dumbbell press 30 by 12.", "Incline dumbbell press", 30, 12),
        Example("Жим лежачи 80 по 8", "Жим лежачи", 80, 8),
        Example("жим ногами двісті десять кілограмів дванадцять разів", "жим ногами", 210, 12),
        Example("bench eighty point one two five kilos for eight", "bench", 80.13, 8),
        Example("bench eighty two point five zero kilos for eight", "bench", 82.5, 8),
        Example("bench eighty point six two kilos for eight", "bench", 80.62, 8),
        Example("przysiad osiemdziesiąt przecinek jeden dwa pięć kilo na osiem", "przysiad", 80.13, 8),
        Example("присідання вісімдесят кома шість два кіло по вісім", "присідання", 80.62, 8),
        Example("bench 3 sets of 8 80 kg", "bench", 80, 8),
        Example("bench 80 kilos 8", "bench", 80, 8),
        Example("bench 80, 8 reps", "bench", 80, 8),
        Example("curl 10, 8 reps", "curl", 10, 8),
        Example("bench 8 at 80", "bench", 80, 8),
        Example("80 for 8 RIR 2 reps", "", 80, 8, 2),
        Example("80 на 8 запас 2 повторення", "", 80, 8, 2),
        Example("80 kg 8 reps RIR 2", "", 80, 8, 2),
        Example("80 kg 2 RIR 8 reps", "", 80, 8, 2),
        Example("bench 80 kg for 8 RPE 8", "bench", 80, 8, 2),
        Example("bench 80 for 8 not to failure", "bench", 80, 8),
        Example("przysiad 80 na 8 nie do upadku", "przysiad", 80, 8),
        Example("присідання 80 на 8 не до відмови", "присідання", 80, 8),
        Example("pull up bodyweight plus 20 kg for 8", "pull up", 20, 8),
        Example("pull up bodyweight with 20 for 8", "pull up", 20, 8),
        Example("pull up bodyweight for 8", "pull up", 0, 8),
        Example("45-Degree Leg Press 100 for 10", "45 Degree Leg Press", 100, 10),
        // Written by Apple's recognizer for spoken pounds.
        Example("Bench £225 for 5 reps.", "Bench", 102.06, 5),
        Example("Bench £80 for 8.", "Bench", 36.29, 8),
        Example("bench 80 kg 8 reps RIR of 2", "bench", 80, 8, 2),
        Example("bench 80 kg 8 reps RIR: 2", "bench", 80, 8, 2),
        Example("bench 80 kg 8 reps RIR, 2", "bench", 80, 8, 2),
        Example("bench 80 kg 8 reps RPE: 8", "bench", 80, 8, 2),
        Example("bench 80 for 8, not a warm-up", "bench", 80, 8),
        Example("wyciskanie 80 na 8, nie rozgrzewka", "wyciskanie", 80, 8),
        Example("жим 80 по 8, не розминка", "жим", 80, 8),
        Example("wyciskanie 80 na 8, to nie była rozgrzewka", "wyciskanie", 80, 8),
        Example("жим 80 по 8, це не була розминка", "жим", 80, 8),
        Example("bench 80 for 8, it was not a warm-up", "bench", 80, 8),
        Example("жим 1 підхід по 8 80 кг", "жим", 80, 8),
        Example("bench 80 kg 8 reps RPE 8, 2 in reserve", "bench", 80, 8, 2),
        Example("bench 80 for 8, not 2 in reserve", "bench", 80, 8),
        Example("bench 80 for 8, not RIR 2", "bench", 80, 8),
        Example("bench 80 for 8, not RPE 8", "bench", 80, 8),
        Example("bench 80 kg not 2 RIR 8 reps", "bench", 80, 8),
        Example("bench 80 kg 2 RIR, 8 reps", "bench", 80, 8, 2),
        Example("wyciskanie 80 na 8, nie zapas 2", "wyciskanie", 80, 8),
        Example("жим 80 по 8, не запас 2", "жим", 80, 8),
        Example("bench 80 kg 8 reps RIR", "bench", 80, 8),
        Example("bench 80 for 8, no reserve", "bench", 80, 8),
        Example("wyciskanie 80 na 8, bez zapasu", "wyciskanie", 80, 8),
        Example("жим 80 по 8, без запасу", "жим", 80, 8),
        Example("bench 80 for 8 RIR 8", "bench", 80, 8, 8),
        Example("80 kg 8 reps reserve of 2", "", 80, 8, 2),
        Example("bench 80 kg for 8 RPE of 8", "bench", 80, 8, 2),
        Example("przysiad 80 razy 8", "przysiad", 80, 8),
        Example("bench 80 times 8", "bench", 80, 8),
        Example("przysiad 80 kg 3 razy 8", "przysiad", 80, 8),
        Example("bench 3 x 8 at 80", "bench", 80, 8),
        Example("squat 10 x 3 at 100", "squat", 100, 3),
        Example("przysiad 80 kg 8 razy", "przysiad", 80, 8),
        Example("lateral raise 10 for 12", "lateral raise", 10, 12),
        Example("bench 80 for 8 all to failure", "bench", 80, 8, 0),
        Example("pull up + 20 kg for 8", "pull up", 20, 8),
        Example("bench one oh five for five", "bench", 105, 5),
        Example("bench one oh five kilos for five", "bench", 105, 5),
        Example("bench one oh two point five for five", "bench", 102.5, 5),
        // Joining words inside a name.
        Example("wyciskanie na ławce 80 na 8", "wyciskanie na ławce", 80, 8),
        Example("martwy ciąg z hantlami 40 na 10", "martwy ciąg z hantlami", 40, 10),
        Example("підйом на носки 60 по 15", "підйом на носки", 60, 15),
        Example("curl with dumbbells 12 for 10", "curl with dumbbells", 12, 10),
        Example("80 kg razy 8", "", 80, 8),
        Example("przysiad osiemdziesiąt kilo razy osiem", "przysiad", 80, 8),
    ]

    @Test("Reads a set in three languages", arguments: clear)
    func readsSet(example: Example) {
        let set = SpokenSet(example.text)
        #expect(set.exercise == example.exercise)
        #expect(set.loadKg == example.load)
        #expect(set.reps == example.reps)
        #expect(set.rir == example.rir)
        #expect(!set.isWarmup)
    }

    private static let unclear: [Example] = [
        Example("bench", "bench", nil, nil),
        Example("bench 80", "bench", nil, nil),
        Example("bench 80 kg", "bench", 80, nil),
        Example("pull ups for 12", "pull ups", nil, 12),
        // Three sets of eight, not 3 kg.
        Example("3 x 8", "", nil, 8),
        Example("bench 80 8 2", "bench", nil, nil),
        Example("Wyciskanie leżąc 88", "Wyciskanie leżąc", nil, nil),
        Example("80 kg 90 kg for 5", "", nil, nil),
        Example("bench 900 for 5000", "bench", nil, nil),
        Example("leg press 1,000 pounds for 5", "leg press", 453.59, 5),
        Example("leg press 1,200 pounds for 5", "leg press", nil, 5),
        Example("8 reps in reserve", "", nil, nil, 8),
        // A number in pieces, or one that is something else.
        Example("80. 05 kg", "", nil, nil),
        Example("bench two twenty five pounds", "bench", nil, nil),
        Example("bench eighty zero kg for eight", "bench", nil, nil),
        Example("bench 80 kg rest 2 minutes", "bench rest 2 minutes", 80, nil),
        Example("plank 60 kg 30 seconds", "plank 30 seconds", 60, nil),
        Example("45-Degree Leg Press for 10", "45 Degree Leg Press", nil, 10),
        Example("bench 3 by 8", "bench", nil, 8),
        Example("przysiad 3 po 8", "przysiad", nil, 8),
        Example("присідання 3 по 8", "присідання", nil, 8),
        Example("bench 2 plates for 5", "bench 2 plates", nil, 5),
        Example("for 8 80", "", nil, nil),
        Example("bench 80 kg RPE 3", "bench", 80, nil),
        Example("80 for 8 close to failure", "8 close to failure", nil, nil),
        Example("pull up bodyweight 20 kg for 8", "pull up", nil, 8),
        Example("2 RIR 3", "", nil, nil),
        // "Eighty, eight reps" is written as one number.
        Example("bench 88 reps", "bench", nil, nil),
        Example("bench eighty eight reps", "bench", nil, nil),
        Example("przysiad 88 powtórzeń", "przysiad", nil, nil),
        Example("присідання 88 повторень", "присідання", nil, nil),
        Example("pull up bodyweight 25 reps", "pull up", 0, 25),
        Example("przysiad 3 razy 8", "przysiad", nil, 8),
        Example("bench 80 kg reserve of 2", "bench", 80, nil, 2),
        Example("bench 80 kg RPE of 8", "bench", 80, nil, 2),
        Example("bench 80 kg RPE about 8", "bench", 80, nil, 2),
        Example("bench 80 for 8 RPE", "bench", nil, nil),
        // A decimal said with "and".
        Example("Присідання 82 і 5 на 8", "Присідання", nil, nil),
        Example("przysiad 82 i 5 na 8", "przysiad", nil, nil),
        // Eight reps at 80, or 8 kg.
        Example("Присідання 8 по 80", "Присідання", nil, nil),
        Example("bench 8 x 80", "bench", nil, nil),
        Example("жим лежачи 8 на 80", "жим лежачи", nil, nil),
        // Percent of a best lift, and other symbols.
        Example("Squat 80% for 5.", "Squat", nil, nil),
        Example("pull up -20 kg for 8", "pull up", nil, nil),
        Example("bench 80-90 kg for 8", "bench", nil, nil),
        Example("bench 80/8", "bench", nil, nil),
        Example("bench $80 for 8", "bench", nil, nil),
        Example("assisted pull up minus 20 for 8", "assisted pull up minus", nil, nil),
        // A zero between two numbers is a piece of one.
        Example("bench 1 oh 5 for 5", "bench 1 oh", nil, nil),
        // Ten reps of 20 kg, or the other way round.
        Example("przysiad 10 po 20", "przysiad", nil, nil),
        Example("присідання 10 по 20", "присідання", nil, nil),
        Example("bench 80 kg 8 reps 1 or 2 in reserve", "bench", 80, 8),
        Example("bench 80 kg 8 reps one to two in reserve", "bench", 80, 8),
        Example("bench 80 kg 8 to 10 reps", "bench", nil, nil),
        Example("bench 80 kg 8 reps RIR 1-2", "bench", 80, 8),
        Example("bench 80 kg 8 reps RIR 1 or 2", "bench", 80, 8),
        Example("bench 80 kg 8 reps 1-2 RIR", "bench", 80, 8),
        Example("bench 80 kg 8 reps 1-2 in reserve", "bench", 80, 8),
        Example("bench 80 kg 8 reps 1–2 in reserve", "bench", 80, 8),
        Example("bench 80 kg 8 reps not 1-2 in reserve", "bench", 80, 8),
        Example("bench 80 kg 8 reps RPE 8-9", "bench", 80, 8),
        Example("bench 80 kg 8 reps RPE 8 or 9", "bench", 80, 8),
        Example("bench 80 kg 8 reps RPE 8 to 9", "bench", 80, 8),
        Example("bench 80 kg 8 reps RPE of 8-9", "bench", 80, 8),
        Example("bench 80 kg 8 reps RPE 9, 3 in reserve", "bench", 80, 8),
        Example("bench 80 kg 8 reps to failure, 2 in reserve", "bench", 80, 8),
        Example("przysiad 80 na 8, 1-2 w zapasie", "przysiad", 80, 8),
        Example("przysiad 80 na 8, RPE 8 albo 9", "przysiad", 80, 8),
        Example("присідання 80 на 8, 1-2 в запасі", "присідання", 80, 8),
        Example("присідання 80 на 8, RPE 8 або 9", "присідання", 80, 8),
        Example("pull up bodyweight minus 20 for 8", "pull up minus", nil, nil),
        Example("pull up bodyweight -20 kg for 8", "pull up", nil, nil),
        // Two left, not none.
        Example("bench 80 kg 8 reps 2 to failure", "bench", 80, 8),
        // Out-of-range reserve is dropped, never read as reps.
        Example("80 kg RIR 12", "", 80, nil),
        Example("bench 80 kg 12 reps in reserve", "bench", 80, nil),
        Example("80 kg zapas 12", "", 80, nil),
        Example("80 кг запас 12", "", 80, nil),
        Example("80 for 8 RIR 1.5", "", 80, 8),
        // Unlabeled numbers on both sides of RIR stay ambiguous, never swapped.
        Example("80 kg 8 RIR: 2", "", 80, nil),
        Example("80 kg 8 RIR, 2", "", 80, nil),
        Example("80 kg 8 zapas: 2", "", 80, nil),
        Example("80 кг 8 запас: 2", "", 80, nil),
        Example("", "", nil, nil),
    ]

    @Test("Leaves out what was not said clearly", arguments: unclear)
    func neverInvents(example: Example) {
        let set = SpokenSet(example.text)
        #expect(set.exercise == example.exercise)
        #expect(set.loadKg == example.load)
        #expect(set.reps == example.reps)
        #expect(set.rir == example.rir)
    }

    @Test("Every catalog name can be said before the numbers")
    func namesBeforeNumbers() {
        for name in ExerciseCatalog.all.map(\.name) {
            let set = SpokenSet("\(name) 80 kg for 8")
            #expect(set.loadKg == 80 && set.reps == 8, "\(name)")
            #expect(
                ExerciseCatalog.exercise(spoken: set.exercise, own: [])?.name
                    == ExerciseCatalog.exercise(spoken: name, own: [])?.name,
                "\(set.exercise)"
            )
        }
    }

    @Test("Stopping before failure does not mean nothing was left", arguments: [
        "bench 80 kg for 8 not quite to failure", "bench 80 kg for 8 didn't go to failure",
        "bench 80 kg for 8 not all the way to failure", "przysiad 100 na 5 nie całkiem do upadku",
        "присідання 100 на 5 не зовсім до відмови",
    ])
    func notToFailure(text: String) {
        #expect(SpokenSet(text).rir == nil)
    }
}

extension SpokenSetTests {
    @Test("A name said for the opposite movement opens nothing", arguments: [
        ("Internal Rotation", "external rotation"), ("External Rotation", "internal rotation"),
        ("Cable Internal Rotation", "cable external rotation"), ("Hip Adductors", "hip abductors"),
        ("Зведення ніг", "розведення ніг"), ("Розведення ніг", "зведення ніг"),
    ])
    func oppositeNames(own: String, said: String) {
        let exercises = [NamedExercise(name: own, id: nil)]
        #expect(ExerciseCatalog.exercise(spoken: said, own: exercises) == nil)
        #expect(ExerciseCatalog.exercise(spoken: own, own: exercises)?.name == own)
    }

    @Test(
        "Hears a warm-up",
        arguments: ["warm-up bench 40 for 10", "rozgrzewka bench 40 na 10", "розминка bench 40 по 10"]
    )
    func warmup(text: String) {
        let set = SpokenSet(text)
        #expect(set.isWarmup)
        #expect(set.exercise == "bench")
        #expect(set.loadKg == 40)
        #expect(set.reps == 10)
    }

    @Test("A spoken name finds one exercise or none", arguments: [
        ("bench", "flat_bb_bench"),
        ("RDL", "romanian_deadlift"),
        ("przysiad", "back_squat"),
        ("жим лежачи", "flat_bb_bench"),
        ("wyciskania sztanga leżąc", "flat_bb_bench"),
        ("deadlift", nil),
        // The catalog has only one kind of each, which was not said. The list then offers it.
        ("dumbbell curl", nil),
        ("uginanie ramion z hantlami", nil),
        ("підйом гантелей на біцепс", nil),
        ("front raise", nil),
        ("lunges", nil),
        ("uginanie ramion z hantlami na ławce skośnej", "incline_db_curl"),
        ("press", nil),
        // The start of a word is not a word, and these names fit several exercises.
        ("PR", nil), ("push", nil), ("ham", nil), ("lat", nil), ("all", nil), ("pod", nil), ("przy", nil),
        ("крос", nil), ("hammers", "hammer_curl"), ("face pulls", "cable_face_pull"),
        ("calf raise", nil), ("wspięcia na palce", nil), ("seated row", nil), ("francuz", nil),
        ("modlitewnik", nil), ("overhead extension", nil), ("glute kickback", nil), ("wrist curl", nil),
        ("wyciskanie na maszynie", nil), ("розведення рук у кросовері", nil),
        ("helicopter", nil),
        ("", nil),
    ])
    func exercise(text: String, id: String?) {
        #expect(ExerciseCatalog.exercise(spoken: text, own: [])?.id == id)
    }

    @Test("An opposite one letter away is another exercise")
    func opposites() {
        let own = [NamedExercise(name: "Hip Abduction", id: "abduction")]
        #expect(ExerciseCatalog.exercise(spoken: "hip adduction", own: own) == nil)
        #expect(ExerciseCatalog.exercise(spoken: "hip abduction", own: own)?.id == "abduction")
    }

    @Test("The user's own exercise wins over the catalog")
    func ownExercise() {
        let own = [
            NamedExercise(name: "Deadlift", id: "deadlift"),
            NamedExercise(name: "Bench", id: "my-bench"),
        ]
        #expect(ExerciseCatalog.exercise(spoken: "deadlift", own: own)?.id == "deadlift")
        #expect(ExerciseCatalog.exercise(spoken: "bench", own: own)?.id == "my-bench")
        let twice = own + [NamedExercise(name: "deadlift", id: "other")]
        #expect(ExerciseCatalog.exercise(spoken: "deadlift", own: twice) == nil)
    }
}
