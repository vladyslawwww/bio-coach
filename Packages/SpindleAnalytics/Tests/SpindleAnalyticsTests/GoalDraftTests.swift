import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Goals while they are edited")
struct GoalDraftTests {
    private let now = Date(timeIntervalSince1970: 1_760_000_000)

    private func draft(
        weight: Double = 82.4,
        height: Double? = 181,
        measured: Double? = nil,
        result: BodyGoal? = nil,
        food: NutritionDailyTarget? = NutritionDailyTarget(
            caloriesKcal: 2400, proteinGrams: 160, carbsGrams: 250, fatGrams: 70
        )
    ) -> GoalDraft {
        GoalDraft(
            saved: GoalSettings(result: result, pillars: .standard, food: food),
            body: GoalPlan.Body(weightKg: weight, waistCm: nil, heightCm: height, measuredKcal: measured),
            now: now
        )
    }

    @Test("A new result starts by holding, and removing it brings the saved food back")
    func choose() {
        var goals = draft()
        #expect(!goals.isChanged)
        goals.choose(.weight)
        #expect(goals.result?.target == 82.4)
        #expect(goals.result?.pacePerWeek == 0)
        #expect(goals.fastest == nil)
        #expect(goals.food?.caloriesKcal == 2450)
        #expect(goals.food?.carbsGrams == 250)
        #expect(goals.food?.fatGrams == 70)
        #expect(goals.isChanged)
        goals.choose(nil)
        #expect(goals.result == nil)
        #expect(goals.food?.caloriesKcal == 2400)
        #expect(!goals.isChanged)
        goals.choose(.waist)
        #expect(goals.result == nil)
    }

    @Test("Targets go to round halves, and the pace starts in the middle and keeps its value")
    func steps() throws {
        var goals = draft()
        goals.choose(.weight)
        goals.stepTarget(up: false)
        #expect(goals.result?.target == 82)
        #expect(goals.result?.start == 82.4)
        #expect(goals.result?.startedOn == now)
        #expect(try abs(#require(goals.result).pacePerWeek - 0.4) < 0.001)
        goals.setPace(0.62)
        #expect(try abs(#require(goals.result).pacePerWeek - 0.6) < 0.001)
        goals.stepTarget(up: false)
        #expect(goals.result?.target == 81.5)
        #expect(try abs(#require(goals.result).pacePerWeek - 0.6) < 0.001)
        #expect(goals.food?.caloriesKcal == 1800)
        // Past today's weight the goal turns into a gain, with a pace that fits one.
        goals.stepTarget(up: true)
        goals.stepTarget(up: true)
        #expect(goals.result?.target == 82.5)
        #expect(goals.result?.changePerWeek == 0.2)
    }

    @Test("The pace never leaves its limits")
    func pace() throws {
        var goals = draft()
        goals.choose(.weight)
        goals.setPace(0.5)
        #expect(goals.result?.pacePerWeek == 0)
        goals.stepTarget(up: false)
        goals.setPace(3)
        #expect(try abs(#require(goals.result).pacePerWeek - 0.8) < 0.001)
        #expect(goals.fastest?.limit == .muscle)
        goals.setPace(0)
        #expect(goals.result?.pacePerWeek == GoalPlan.paceStep)
    }

    @Test("A target stops at the lowest healthy weight")
    func lowest() {
        // BMI 18.5 at 181 cm is 60.6 kg, and targets move in halves.
        var goals = draft(weight: 61.5)
        goals.choose(.weight)
        for _ in 0 ..< 5 {
            goals.stepTarget(up: false)
        }
        #expect(goals.result?.target == 61)
        var under = draft(weight: 58)
        under.choose(.weight)
        under.stepTarget(up: false)
        #expect(under.result?.target == 58)
        under.stepTarget(up: true)
        #expect(under.result?.target == 58.5)
    }

    @Test("A reached goal has no pace, offers food that holds, and can be held")
    func arrived() throws {
        let goal = try BodyGoal(measure: .weight, start: 84, startedOn: now, target: 80, pacePerWeek: 0.5)
        var goals = draft(
            weight: 79.8, result: goal, food: NutritionDailyTarget(caloriesKcal: 1850, proteinGrams: 145)
        )
        #expect(goals.hasArrived)
        #expect(goals.fastest == nil)
        goals.setPace(0.3)
        #expect(!goals.isChanged)
        #expect(goals.correctedFood?.caloriesKcal == 2400)
        goals.hold()
        #expect(goals.result?.target == 79.8)
        #expect(goals.result?.pacePerWeek == 0)
        #expect(goals.food?.caloriesKcal == 2400)
        goals.choose(nil)
        #expect(goals.food?.caloriesKcal == 2400)
    }

    @Test("A pace that became too fast is named, and food follows the slower one")
    func tooFast() throws {
        let goal = try BodyGoal(measure: .weight, start: 100, startedOn: now, target: 75, pacePerWeek: 1)
        let food = NutritionDailyTarget(caloriesKcal: 1900, proteinGrams: 175)
        #expect(!draft(weight: 100, result: goal, food: food).isTooFast)
        let goals = draft(weight: 80, result: goal, food: food)
        #expect(goals.isTooFast)
        #expect(goals.correctedFood?.caloriesKcal == 1500)
    }

    @Test("A change from outside comes in, and edits on the screen stay")
    func refresh() throws {
        var goals = draft()
        goals.steps = 9000
        goals.workouts = 5
        let food = NutritionDailyTarget(caloriesKcal: 2000, proteinGrams: 150)
        let pillars = try PillarGoalThresholds(
            dailyStepGoal: 6000, sleepHoursGoal: 7, weeklyWorkoutTarget: 2, weeklyCheckInTarget: 3
        )
        goals.refresh(saved: GoalSettings(result: nil, pillars: pillars, food: food), body: goals.body)
        #expect(goals.steps == 9000)
        #expect(goals.workouts == 5)
        #expect(goals.checkIns == 3)
        #expect(goals.sleepHours == 7)
        #expect(goals.food == food)
        #expect(goals.saved.food == food)
        goals.choose(.weight)
        goals.checkIns = 4
        goals.sleepHours = 8
        let edited = goals
        goals.refresh(saved: .init(result: nil, pillars: .standard, food: nil), body: nil)
        #expect(goals.result == edited.result)
        #expect(goals.food == edited.food)
        #expect(goals.checkIns == 4)
        #expect(goals.sleepHours == 8)
        #expect(goals.body == nil)
    }

    @Test("Losing is not offered when food could not go lower")
    func nothingToCut() {
        var goals = draft(weight: 50, height: nil, measured: 1220)
        goals.choose(.weight)
        goals.stepTarget(up: false)
        #expect(goals.result?.target == 50)
        #expect(goals.result?.pacePerWeek == 0)
    }

    @Test("Food is offered again only once measured use moved it by 100 kcal")
    func correctedFood() throws {
        let goal = try BodyGoal(measure: .weight, start: 84, startedOn: now, target: 78, pacePerWeek: 0.5)
        let food = NutritionDailyTarget(caloriesKcal: 2000, proteinGrams: 150, carbsGrams: 200)
        #expect(draft(result: goal, food: food).correctedFood == nil)
        #expect(draft(measured: 2600, result: goal, food: food).correctedFood == nil)
        var goals = draft(measured: 2650, result: goal, food: food)
        #expect(goals.correctedFood?.caloriesKcal == 2100)
        goals.useCorrectedFood()
        #expect(goals.food?.caloriesKcal == 2100)
        #expect(goals.food?.carbsGrams == 200)
        #expect(goals.correctedFood == nil)
        #expect(goals.isChanged)
    }

    @Test("Each pillar goal is saved as edited")
    func settings() throws {
        let edits: [(inout GoalDraft) -> Void] = [
            { $0.steps = 8000 }, { $0.workouts = 3 }, { $0.checkIns = 7 }, { $0.sleepHours = 7.5 },
        ]
        for edit in edits {
            var goals = draft()
            edit(&goals)
            #expect(goals.isChanged)
        }
        var goals = draft()
        edits.forEach { $0(&goals) }
        let saved = try goals.settings()
        #expect(try saved.pillars == PillarGoalThresholds(
            dailyStepGoal: 8000, sleepHoursGoal: 7.5, weeklyWorkoutTarget: 3, weeklyCheckInTarget: 7
        ))
        #expect(saved.food == goals.saved.food)
    }
}
