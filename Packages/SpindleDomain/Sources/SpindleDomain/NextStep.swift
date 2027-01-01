public import Foundation

/// The kind of thing that is next. Each one has its own scene.
public enum NextAction: String, CaseIterable, Codable, Sendable {
    case weighIn, drink, eat, walk, train, checkIn, windDown, rest, covered

    init(_ kind: RoutineItemKind) {
        self = switch kind {
        case .weighIn, .bodyMeasurements: .weighIn
        case .hydrationTarget, .morningSupplements, .eveningSupplements, .caffeineLog: .drink
        case .workoutOrMVS: .train
        case .moodEnergyCheckIn: .checkIn
        case .eveningCloseout: .windDown
        }
    }
}

/// What is next, in the same words on iPhone, widgets and Watch.
public struct NextStep: Equatable, Sendable {
    public let action: NextAction
    public let headline: String
    public let detail: String
    /// Whose colour the first number in `detail` gets.
    public let pillar: PillarKind?

    public init(action: NextAction, headline: String, detail: String, pillar: PillarKind?) {
        self.action = action
        self.headline = headline
        self.detail = detail
        self.pillar = pillar
    }

    /// A step that is due comes first. With none left, it is the first goal that is still open.
    public init(
        due: TodayGlance.Step?, goals: [TodayGlance.Goal], water: TodayGlance.Water, slot: RoutineSlot
    ) {
        let inUse = goals.filter { $0.progress != nil }
        if !inUse.isEmpty, inUse.allSatisfy(\.isMet) {
            self = Self.covered(optional: due)
        } else if let due {
            self = Self.step(due, goals: goals, water: water)
        } else if let open = inUse.first(where: { !$0.isMet && $0.pillar != .sleep }) {
            self = Self.goal(open)
        } else {
            self = slot == .evening
                ? Self(
                    action: .windDown,
                    headline: "Time to slow down.",
                    detail: "Nothing else tonight.",
                    pillar: nil
                )
                : Self(
                    action: .rest,
                    headline: "Nothing to do now.",
                    detail: "The next step comes later.",
                    pillar: nil
                )
        }
    }

    private static func covered(optional: TodayGlance.Step?) -> Self {
        Self(
            action: .covered,
            headline: "Today is covered.",
            detail: optional
                .map { "\($0.title) is still there if you want it." } ?? "Nothing else needs you today.",
            pillar: nil
        )
    }

    private static func step(
        _ step: TodayGlance.Step, goals: [TodayGlance.Goal], water: TodayGlance.Water
    ) -> Self {
        let action = NextAction(step.kind)
        func make(_ headline: String, _ detail: String, _ pillar: PillarKind?) -> Self {
            Self(action: action, headline: headline, detail: detail, pillar: pillar)
        }
        switch step.kind {
        case .weighIn: return make("Time to weigh in.", "It keeps your food goal accurate.", .food)
        case .bodyMeasurements: return make("Time to measure.", "It shows what the scale cannot.", .food)
        case .hydrationTarget:
            let left = water.routine.dailyGoalMillilitres - water.loggedMillilitres
            return make("Time for a drink.", "\(max(0, left).formatted()) mL to go today.", .food)
        case .workoutOrMVS:
            let week = goals.first { $0.pillar == .strength && $0.progress != nil }?.reading
            return make("Time to train.", week ?? step.detail, .strength)
        case .moodEnergyCheckIn: return make("How are you?", "Any answer counts.", .mind)
        case .eveningCloseout: return make("Time to slow down.", "Look back at today, then rest.", .sleep)
        case .morningSupplements, .eveningSupplements, .caffeineLog:
            return make("\(step.title).", step.detail, .food)
        }
    }

    private static func goal(_ goal: TodayGlance.Goal) -> Self {
        let (action, headline): (NextAction, String) = switch goal.pillar {
        case .food: (.eat, "Time to eat.")
        case .movement: (.walk, "Get some air.")
        case .strength: (.train, "Time to train.")
        case .mind: (.checkIn, "How are you?")
        case .sleep: (.windDown, "Time to slow down.")
        }
        return Self(action: action, headline: headline, detail: goal.reading, pillar: goal.pillar)
    }
}

public extension TodayGlance {
    func next(at date: Date) -> NextStep {
        if isPaused {
            return NextStep(
                action: .rest, headline: "Your routine is paused.", detail: "Nothing is due.", pillar: nil
            )
        }
        return NextStep(
            due: steps(at: date).first,
            goals: goals,
            water: water,
            slot: slotStarts.last { $0.date <= date }?.slot ?? .daytime
        )
    }
}
