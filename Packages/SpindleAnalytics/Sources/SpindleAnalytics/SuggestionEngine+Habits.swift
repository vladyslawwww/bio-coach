import SpindleDomain

/// What the last four weeks show about single steps.
extension SuggestionEngine {
    static func unused(_ kind: RoutineItemKind, _ context: Context) -> Suggestion? {
        let use = context.use
        guard
            let name = kind.removable, let item = context.config.item(kind: kind), item.isEnabled,
            item.cadenceDays == 1, use.usedDays >= enoughDays, use.share(kind) <= 0.2
        else { return nil }
        let isNeeded = kind == .weighIn && context.goals.result?.measure == .weight
        let reason = use.done(kind) == 0
            ? "You used Spindle on \(use.usedDays) of the last \(StepUse.days) days, and never did this."
            : "You did it on \(use.done(kind)) of \(use.usedDays) days."
        return Suggestion(
            from: isNeeded ? .everyDays(kind, 1) : .place(kind, item.slot),
            to: isNeeded ? .everyDays(kind, 3) : .place(kind, nil),
            title: isNeeded ? "Weigh in every 3 days" : "Take \(name) off your list",
            reason: isNeeded ? "\(reason) Your goal needs no more than that." : reason,
            pillar: kind.pillar
        )
    }

    static func moved(_ kind: RoutineItemKind, _ context: Context) -> Suggestion? {
        guard
            let item = context.config.item(kind: kind), item.isEnabled,
            let usual = steadyHabit(kind, context), usual.slot != item.slot
        else { return nil }
        return Suggestion(
            from: .place(kind, item.slot),
            to: .place(kind, usual.slot),
            title: "Move \(kind.plainName) to the \(usual.slot.plainName)",
            reason: "That is when you did it on \(usual.days) of \(usual.of) days.",
            pillar: kind.pillar
        )
    }

    private static func steadyHabit(_ kind: RoutineItemKind, _ context: Context) -> StepUse.Habit? {
        context.use.usualSlot(kind, config: context.config, calendar: context.input.calendar)
            .flatMap { $0.of >= enoughTimes && $0.days * 4 >= $0.of * 3 ? $0 : nil }
    }

    static func missing(_ kind: RoutineItemKind, _ context: Context) -> Suggestion? {
        let use = context.use
        guard
            let item = context.config.item(kind: kind), !item.isEnabled,
            use.usedDays >= enoughDays, use.done(kind) >= enoughTimes, use.share(kind) >= 0.6
        else { return nil }
        return Suggestion(
            from: .place(kind, nil),
            to: .place(kind, steadyHabit(kind, context)?.slot ?? item.slot),
            title: "Put \(kind.plainName) on your list",
            reason: "You did it on \(use.done(kind)) of \(use.usedDays) days.",
            pillar: kind.pillar
        )
    }
}

private extension RoutineItemKind {
    var plainName: String {
        switch self {
        case .weighIn: "the weigh-in"
        case .bodyMeasurements: "measuring"
        case .moodEnergyCheckIn: "the check-in"
        case .morningSupplements: "the morning stack"
        case .caffeineLog: "coffee"
        case .hydrationTarget: "water"
        case .workoutOrMVS: "training"
        case .eveningSupplements: "the evening stack"
        case .eveningCloseout: "the evening closeout"
        }
    }

    /// Nil for steps that a pillar goal asks for anyway, and for supplements, because nothing says how long a
    /// stack has been there.
    var removable: String? {
        switch self {
        case .weighIn, .caffeineLog, .eveningCloseout: plainName
        default: nil
        }
    }

    var pillar: PillarKind {
        switch self {
        case .workoutOrMVS: .strength
        case .moodEnergyCheckIn: .mind
        case .eveningCloseout: .sleep
        default: .food
        }
    }
}

private extension RoutineSlot {
    var plainName: String {
        switch self {
        case .morning: "morning"
        case .daytime: "afternoon"
        case .evening: "evening"
        }
    }
}
