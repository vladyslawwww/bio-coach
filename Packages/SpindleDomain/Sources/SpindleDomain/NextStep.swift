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

    static func covered(optional: TodayGlance.Step?) -> Self {
        Self(
            action: .covered,
            headline: "Today is covered.",
            detail: optional
                .map { "\($0.title) is still there if you want it." } ?? "Nothing else needs you today.",
            pillar: nil
        )
    }

    static func step(_ step: TodayGlance.Step, in day: TodayGlance) -> Self {
        let action = NextAction(step.kind)
        func make(_ headline: String, _ detail: String, _ pillar: PillarKind?) -> Self {
            Self(action: action, headline: headline, detail: detail, pillar: pillar)
        }
        switch step.kind {
        case .weighIn: return make("Time to weigh in.", "It keeps your food goal accurate.", .food)
        case .bodyMeasurements: return make("Time to measure.", "It shows what the scale cannot.", .food)
        case .hydrationTarget:
            return drink(day.water)
        case .workoutOrMVS:
            let week = day.goals.first { $0.pillar == .strength && $0.progress != nil }?.reading
            return train(week ?? step.detail, shortNight: day.shortNight)
        case .moodEnergyCheckIn: return make("How are you?", "Any answer counts.", .mind)
        case .eveningCloseout: return make("Time to slow down.", "Look back at today, then rest.", .sleep)
        case .morningSupplements, .eveningSupplements, .caffeineLog:
            return make("\(step.title).", step.detail, .food)
        }
    }

    static func goal(_ goal: TodayGlance.Goal, action: NextAction, in day: TodayGlance) -> Self {
        func say(_ headline: String) -> Self {
            Self(action: action, headline: headline, detail: goal.reading, pillar: goal.pillar)
        }
        switch action {
        case .drink: return drink(day.water)
        case .train: return train(goal.reading, shortNight: day.shortNight)
        case .eat: return say("Time to eat.")
        case .walk: return say("Get some air.")
        case .checkIn: return say("How are you?")
        case .weighIn, .windDown, .rest, .covered: return say("\(goal.pillar.title).")
        }
    }

    static func nothingLeft(in slot: RoutineSlot, shortNight: String?) -> Self {
        let isEvening = slot == .evening
        return Self(
            action: isEvening ? .windDown : .rest,
            headline: isEvening ? "Time to slow down." : "Nothing to do now.",
            detail: shortNight ?? (isEvening ? "Nothing else tonight." : "The next step comes later."),
            pillar: shortNight == nil ? nil : .sleep
        )
    }

    private static func drink(_ water: TodayGlance.Water) -> Self {
        let left = water.routine.dailyGoalMillilitres - water.loggedMillilitres
        return Self(
            action: .drink,
            headline: "Time for a drink.",
            detail: "\(max(0, left).formatted()) mL to go today.",
            pillar: .food
        )
    }

    /// A short night does not cancel training, but it is worth knowing before the first set.
    private static func train(_ detail: String, shortNight: String?) -> Self {
        Self(
            action: .train,
            headline: "Time to train.",
            detail: shortNight.map { "\($0) Keep it light." } ?? detail,
            pillar: shortNight == nil ? .strength : .sleep
        )
    }
}

public extension TodayGlance {
    func next(at date: Date) -> NextStep {
        next(in: slotStarts.last { $0.date <= date }?.slot ?? .daytime)
    }

    /// A step that is due comes first. With none left, it is the first goal that something can still move.
    func next(in slot: RoutineSlot) -> NextStep {
        if isPaused {
            return NextStep(
                action: .rest, headline: "Your routine is paused.", detail: "Nothing is due.", pillar: nil
            )
        }
        let due = steps.first { $0.slot == slot }
        if goalsInUse == 0 {
            return NextStep(
                action: due.map { NextAction($0.kind) } ?? .rest,
                headline: "Start with one thing.",
                detail: "Whatever you log shows up here.",
                pillar: nil
            )
        }
        if isCovered {
            return .covered(optional: due)
        }
        if let due {
            return .step(due, in: self)
        }
        for goal in goals where goal.progress != nil && !goal.isMet {
            if let action = goal.next {
                return .goal(goal, action: action, in: self)
            }
        }
        return .nothingLeft(in: slot, shortNight: shortNight)
    }
}
