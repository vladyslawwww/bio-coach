public import Foundation
public import SpindleDomain

/// A pillar in plain words: what it is, why it matters, what fills its thread, and answers to what people
/// ask.
/// The page and Clew both read this, so they cannot disagree.
public struct PillarExplanation: Equatable, Sendable {
    public struct Rule: Equatable, Identifiable, Sendable {
        public let name: String
        public let rule: String

        public var id: String {
            name
        }
    }

    public struct Answer: Equatable, Identifiable, Sendable {
        public let question: String
        public let answer: String

        public var id: String {
            question
        }
    }

    public let what: String
    public let why: String
    public let study: URL?
    public let fills: [Rule]
    public let answers: [Answer]

    public init(_ pillar: PillarKind, goal: PillarGoalThresholds) {
        switch pillar {
        case .food: self = .food(goal)
        case .movement: self = .movement(goal)
        case .strength: self = .strength(goal)
        case .mind: self = .mind(goal)
        case .sleep: self = .sleep(goal)
        }
    }

    private init(what: String, why: String, pubMedID: Int, fills: [Rule], answers: [Answer]) {
        self.what = what
        self.why = why
        study = URL(string: "https://pubmed.ncbi.nlm.nih.gov/\(pubMedID)/")
        self.fills = fills
        self.answers = answers
    }

    /// All of it as one text, for Clew.
    public var text: String {
        let rules = fills.map { "\($0.name): \($0.rule)." }
        let asked = answers.map { "\($0.question) \($0.answer)" }
        return ([what, why] + rules + asked).joined(separator: " ")
    }

    private static func food(_ goal: PillarGoalThresholds) -> Self {
        Self(
            what: "What you eat and drink.",
            why: "Calories decide which way your weight goes. Protein helps training turn into muscle.",
            pubMedID: 28_698_222,
            fills: [
                Rule(name: "Protein", rule: "\(percent(goal.proteinTargetRatio)) of your target or more"),
                Rule(name: "Calories", rule: "within a tenth of your target"),
                Rule(name: "Water", rule: "\(percent(goal.hydrationTargetRatio)) of your goal or more"),
            ],
            answers: [
                Answer(
                    question: "Why is my weight not in here?",
                    answer: "Weight is a result, and it moves for many reasons. A thread only holds what you "
                        + "can do today."
                ),
                Answer(
                    question: "Do I have to log all three?",
                    answer: "No. Only what you logged in the last four weeks counts, and each part counts "
                        + "the same."
                ),
            ]
        )
    }

    private static func movement(_ goal: PillarGoalThresholds) -> Self {
        Self(
            what: "How much you move through the day.",
            why: "People who walk more live longer on average. Most of that benefit is in by about 7,000 "
                + "steps a day. This is a link, not proof.",
            pubMedID: 40_713_949,
            fills: [
                Rule(name: "Steps", rule: "\(goal.dailyStepGoal.formatted()) in a day"),
                Rule(name: "Or cardio", rule: "\(PillarGoalThresholds.dailyCardioMinutes) minutes in a day"),
            ],
            answers: [
                Answer(
                    question: "Why are steps and cardio not added up?",
                    answer: "A run gives you both, so adding them would count it twice. The one that is "
                        + "further along fills the thread."
                ),
                Answer(
                    question: "Does stretching count?",
                    answer: "You can log it, but it does not fill this thread, because it does not raise "
                        + "your heart rate like cardio does."
                ),
            ]
        )
    }

    private static func strength(_ goal: PillarGoalThresholds) -> Self {
        Self(
            what: "Training your muscles against resistance.",
            why: "In long studies, people who do it have a 10 to 17% lower risk of dying early. The risk was "
                + "lowest at half an hour to an hour a week. Whether more helps is unclear. This is a link, "
                + "not proof.",
            pubMedID: 35_228_201,
            fills: [
                Rule(
                    name: "A session",
                    rule: "\(PillarGoalThresholds.minimumStrengthWorkingSets) working sets"
                ),
                Rule(name: "A week", rule: count(goal.weeklyWorkoutTarget, "session")),
            ],
            answers: [
                Answer(
                    question: "Do rest days cost me anything?",
                    answer: goal.weeklyWorkoutTarget == 7
                        ? "Your goal is every day, so there are none to spare. A lower goal leaves room."
                        : "No. The day after a session is full. Other rest days show how far your week is, "
                        + "and are full once you reach your goal."
                ),
                Answer(
                    question: "What is a working set?",
                    answer: "A set that is hard enough to train you. Warm-up sets do not count."
                ),
            ]
        )
    }

    private static func mind(_ goal: PillarGoalThresholds) -> Self {
        Self(
            what: "A short check-in on your mood, energy and stress.",
            why: "Writing down how your days go shows what really happened, not what you remember. People "
                +
                "who keep track of a goal also reach it more often. That study is about goals of every kind.",
            pubMedID: 26_479_070,
            fills: [
                Rule(name: "A day", rule: "one check-in"),
                Rule(name: "A week", rule: count(goal.weeklyCheckInTarget, "check-in")),
            ],
            answers: [
                Answer(
                    question: "Does a bad mood lower it?",
                    answer: "Never. Checking in is what counts. A bad day fills the thread as much as a good "
                        + "one."
                ),
                Answer(
                    question: "What if I miss a day?",
                    answer: goal.weeklyCheckInTarget == 7
                        ? "Your goal is every day, so a missed day stays open. A lower goal leaves room."
                        : "That is fine. The goal is for the week, so a day without a check-in shows how "
                        + "far your week is."
                ),
            ]
        )
    }

    private static func sleep(_ goal: PillarGoalThresholds) -> Self {
        Self(
            what: "How long you sleep and how regular it is.",
            why: "In a large study, regular sleepers had a lower risk of dying early, and regularity said "
                + "more about that risk than hours did. This is a link, not proof.",
            pubMedID: 37_738_616,
            fills: [
                Rule(name: "Hours", rule: "\(SpindleDuration.text(hours: goal.sleepHoursGoal)) or more"),
                Rule(name: "Regular bedtime", rule: "within an hour of your usual"),
            ],
            answers: [
                Answer(
                    question: "I work shifts. What is my usual time?",
                    answer: "The middle of your last two weeks, not a fixed hour. It starts to count after "
                        + "five nights."
                ),
                Answer(
                    question: "Where does this come from?",
                    answer: "Apple Health, when you wear a watch or use a sleep app at night, or the hours "
                        + "you enter yourself. Without either, today's thread stays empty and your averages "
                        + "skip the night."
                ),
            ]
        )
    }

    private static func percent(_ ratio: Double) -> String {
        "\(Int((ratio * 100).rounded()))%"
    }

    private static func count(_ number: Int, _ noun: String) -> String {
        "\(number) \(noun)\(number == 1 ? "" : "s")"
    }
}
