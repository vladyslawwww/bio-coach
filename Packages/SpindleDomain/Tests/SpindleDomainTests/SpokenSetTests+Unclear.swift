import SpindleDomain
import Testing

extension SpokenSetTests {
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
        Example("bench 80 kg, set 3", "bench", 80, nil, nil),
        Example("bench, set 3 at 80 kg", "bench", 80, nil, nil),
        Example("bench set 3 for 8", "bench", nil, 8, nil),
        Example("przysiad 100 kg seria 2", "przysiad", 100, nil, nil),
        Example("przysiad seria 3 na 8", "przysiad", nil, 8, nil),
        Example("жим лежачи 80 кг підхід 2", "жим лежачи", 80, nil, nil),
        Example("присідання 100 кг сет 3", "присідання", 100, nil, nil),
        Example("присідання підхід 2 на 8", "присідання", nil, 8, nil),
        Example("bench 80 kg 8 RIR 2 reps", "bench", 80, nil, nil),
        Example("przysiad 80 kg 8 zapas 2 powtórzenia", "przysiad", 80, nil, nil),
        Example("присідання 80 кг 8 запас 2 повторення", "присідання", 80, nil, nil),
        Example("bench 80 for 8, 2 reps to failure", "bench", 80, 8, nil),
        Example("bench 80 kg 8 reps, 1 rep to failure", "bench", 80, 8, nil),
        Example("przysiad 80 na 8, 2 powtórzenia do upadku", "przysiad", 80, 8, nil),
        Example("присідання 80 кг 8 повторень, 2 повторення до відмови", "присідання", 80, 8, nil),
        Example("bench 80 kg, 1 - 2 RIR", "bench", 80, nil, nil),
        Example("bench 80 kg, RIR 1 - 2", "bench", 80, nil, nil),
        Example("bench 80 for 8, 1 – 2 in reserve", "bench", 80, 8, nil),
        Example("bench 80 for 8, RPE 8 – 9", "bench", 80, 8, nil),
        Example("bench 80 for 8, 1 ~ 2 in reserve", "bench", 80, 8, nil),
        Example("bench 80 for 8, RIR 1 – 2", "bench", 80, 8, nil),
        Example("pull up - 20 kg for 8", "pull up", nil, nil, nil),
        Example("pull up bodyweight, minus 20 for 8", "pull up minus", nil, nil, nil),
        Example("przysiad 80 kilo i pół 8 powtórzeń", "przysiad pół", nil, nil, nil),
        Example("squat 10 x 10", "squat", nil, 10, nil),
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
}
