/// The wanted result and the pillar goals, saved and undone together.
public struct GoalSettings: Codable, Equatable, Sendable {
    public var result: BodyGoal?
    public var pillars: PillarGoalThresholds
    public var food: NutritionDailyTarget?

    public init(result: BodyGoal?, pillars: PillarGoalThresholds, food: NutritionDailyTarget?) {
        self.result = result
        self.pillars = pillars
        self.food = food
    }
}
