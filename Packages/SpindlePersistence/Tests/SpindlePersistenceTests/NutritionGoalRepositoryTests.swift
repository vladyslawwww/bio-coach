import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Test("Daily goals and the approved week survive reopening and change separately")
func goalsSurviveReopening() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        if FileManager.default.fileExists(atPath: directory.path) {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
    }
    let file = directory.appending(path: "nutrition.json")
    let first = NutritionGoalRepository(file: file)
    #expect(try await first.loadDailyGoals() == nil)
    let goals = NutritionDailyTarget(caloriesKcal: 2150, proteinGrams: 155, carbsGrams: 220, fatGrams: 70)
    try await first.saveDailyGoals(goals)
    let agreement = try NutritionTargetAgreement(
        weekStart: Date(timeIntervalSince1970: 1_736_121_600),
        weeklyCaloriesKcal: 14000,
        weeklyProteinGrams: 1050,
        minimumDailyTarget: NutritionDailyTarget(caloriesKcal: 1800, proteinGrams: 130),
        maximumDailyTarget: NutritionDailyTarget(caloriesKcal: 2200, proteinGrams: 170)
    )
    try await first.saveTargetAgreement(agreement)

    let reopened = NutritionGoalRepository(file: file)
    #expect(try await reopened.loadDailyGoals() == goals)
    #expect(try await reopened.loadTargetAgreement() == agreement)
    try await reopened.saveDailyGoals(nil)
    #expect(try await reopened.loadDailyGoals() == nil)
    #expect(try await reopened.loadTargetAgreement() == agreement)
}
