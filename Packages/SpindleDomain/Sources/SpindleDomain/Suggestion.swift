/// The day and the goals, as far as a suggestion may change them.
public struct AdjustableSettings: Equatable, Sendable {
    public var routine: DailyRoutineConfig
    public var food: NutritionDailyTarget?

    public init(routine: DailyRoutineConfig, food: NutritionDailyTarget?) {
        self.routine = routine
        self.food = food
    }

    var all: [SuggestedSetting] {
        let goals = routine.pillarThresholds
        let steps = RoutineItemKind.allCases.compactMap { routine.item(kind: $0) }.flatMap { item in
            [
                .isOnList(item.kind, item.isEnabled), .slot(item.kind, item.slot),
                .everyDays(item.kind, item.cadenceDays),
            ] as [SuggestedSetting]
        }
        return steps + [
            .steps(goals.dailyStepGoal), .workouts(goals.weeklyWorkoutTarget),
            .checkIns(goals.weeklyCheckInTarget),
        ] + (food.map { [.food($0)] } ?? [])
    }
}

/// One setting with a value.
public enum SuggestedSetting: Codable, Equatable, Sendable {
    case isOnList(RoutineItemKind, Bool)
    case slot(RoutineItemKind, RoutineSlot)
    case everyDays(RoutineItemKind, Int)
    case steps(Int)
    case workouts(Int)
    case checkIns(Int)
    case food(NutritionDailyTarget)

    /// The same for every value of one setting.
    public var key: String {
        switch self {
        case let .isOnList(kind, _): "\(kind.rawValue).isOnList"
        case let .slot(kind, _): "\(kind.rawValue).slot"
        case let .everyDays(kind, _): "\(kind.rawValue).everyDays"
        case .steps: "steps"
        case .workouts: "workouts"
        case .checkIns: "checkIns"
        case .food: "food"
        }
    }

    public func applied(to settings: AdjustableSettings) throws -> AdjustableSettings {
        var next = settings
        switch self {
        case let .isOnList(kind, isOn):
            next.routine = try settings.routine.updatingItem(kind) { id in
                try settings.routine.updatingItem(id: id, isEnabled: isOn)
            }
        case let .slot(kind, slot):
            next.routine = try settings.routine.updatingItem(kind) { id in
                try settings.routine.updatingItem(id: id, slot: slot)
            }
        case let .everyDays(kind, days):
            next.routine = try settings.routine.updatingItem(kind) { id in
                try settings.routine.updatingItem(id: id, cadenceDays: days)
            }
        case let .steps(value): next.routine = try settings.routine.replacingGoals(steps: value)
        case let .workouts(value): next.routine = try settings.routine.replacingGoals(workouts: value)
        case let .checkIns(value): next.routine = try settings.routine.replacingGoals(checkIns: value)
        case let .food(target): next.food = target
        }
        return next
    }
}

private extension DailyRoutineConfig {
    func updatingItem(
        _ kind: RoutineItemKind, _ change: (String) throws -> DailyRoutineConfig
    ) throws -> DailyRoutineConfig {
        guard let item = item(kind: kind) else { return self }
        return try change(item.id)
    }

    func replacingGoals(
        steps: Int? = nil, workouts: Int? = nil, checkIns: Int? = nil
    ) throws -> DailyRoutineConfig {
        let old = pillarThresholds
        return try replacing(pillarThresholds: PillarGoalThresholds(
            dailyStepGoal: steps ?? old.dailyStepGoal,
            sleepHoursGoal: old.sleepHoursGoal,
            proteinTargetRatio: old.proteinTargetRatio,
            hydrationTargetRatio: old.hydrationTargetRatio,
            weeklyWorkoutTarget: workouts ?? old.weeklyWorkoutTarget,
            weeklyCheckInTarget: checkIns ?? old.weeklyCheckInTarget
        ))
    }
}

/// A change to one setting that someone can try, with the facts it is based on.
public struct Suggestion: Codable, Equatable, Identifiable, Sendable {
    public let from: SuggestedSetting
    public let to: SuggestedSetting
    public let title: String
    public let reason: String
    /// Whose colour the first number in `reason` gets.
    public let pillar: PillarKind

    public var id: String {
        to.key
    }

    public init(
        from: SuggestedSetting, to: SuggestedSetting, title: String, reason: String, pillar: PillarKind
    ) {
        self.from = from
        self.to = to
        self.title = title
        self.reason = reason
        self.pillar = pillar
    }
}
