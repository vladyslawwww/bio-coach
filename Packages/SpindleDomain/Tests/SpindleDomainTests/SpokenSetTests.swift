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
        Example("80 kg 90 kg for 5", "", nil, 5),
        Example("bench 900 for 5000", "bench", nil, nil),
        Example("leg press 1,000 pounds for 5", "leg press", 453.59, 5),
        Example("leg press 1,200 pounds for 5", "leg press", nil, 5),
        Example("8 reps in reserve", "", nil, nil, 8),
        // A number in pieces, or one that is something else.
        Example("80. 05 kg", "", nil, nil),
        Example("bench two twenty five pounds", "bench", nil, nil),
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
        ("press", nil),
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
