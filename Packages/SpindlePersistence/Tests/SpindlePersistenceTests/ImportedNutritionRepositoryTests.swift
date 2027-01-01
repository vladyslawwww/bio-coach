import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Test("AC-2 replaces corrected dates, persists across reopen, and undoes the last changed import")
func fitatuImportRoundTrip() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        if FileManager.default.fileExists(atPath: directory.path) {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch {
                Issue.record(error)
            }
        }
    }
    let file = directory.appending(path: "nutrition.json")
    let first = ImportedNutritionRepository(file: file)
    let original = importedDay(calories: 1700)
    let revised = importedDay(calories: 1800, targetCalories: 2500)
    let corrected = importedDay(calories: 1800, targetCalories: 2200)
    #expect(try await first.replace(with: [original]) == [original])
    #expect(try await first.replace(with: [revised]) == [corrected])
    #expect(try await first.replace(with: [revised]) == [corrected])
    let reopened = ImportedNutritionRepository(file: file)
    #expect(try await reopened.fetchAll() == [corrected])
    #expect(try await reopened.undo() == [original])
    #expect(try await reopened.undo() == [original])
}

@Test("In-memory Fitatu import can be undone without a file")
func inMemoryFitatuImportUndo() async throws {
    let repository = ImportedNutritionRepository(file: nil)
    let lateEvidence = importedDay(calories: 1800)
    #expect(try await repository.fetchAll().isEmpty)
    #expect(try await repository.replace(with: [lateEvidence]) == [lateEvidence])
    #expect(try await repository.fetchAll() == [lateEvidence])
    #expect(try await repository.undo().isEmpty)
}

@Test("AC-1 persists the approved week across late import revisions")
func nutritionAgreementSurvivesRevisions() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        if FileManager.default.fileExists(atPath: directory.path) {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
    }
    let file = directory.appending(path: "nutrition.json")
    let first = ImportedNutritionRepository(file: file)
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
    _ = try await first.replace(with: [importedDay(calories: 1700)])

    let reopened = ImportedNutritionRepository(file: file)
    #expect(try await reopened.loadDailyGoals() == goals)
    #expect(try await reopened.loadTargetAgreement() == agreement)
    #expect(try await reopened.replace(with: [importedDay(calories: 1900)]).first?.nutrition?
        .caloriesKcal == 1900)
    #expect(try await reopened.loadTargetAgreement() == agreement)
    try await reopened.saveDailyGoals(nil)
    #expect(try await reopened.loadDailyGoals() == nil)
    #expect(try await reopened.loadTargetAgreement() == agreement)
}

private func importedDay(calories: Int, targetCalories: Int = 2200) -> DailyHealthSnapshot {
    DailyHealthSnapshot(
        id: "2026-11-29",
        day: Date(timeIntervalSince1970: 1_795_910_400),
        steps: 0,
        activeEnergyKcal: 0,
        nutrition: DailyNutrition(
            caloriesKcal: calories,
            proteinGrams: 120,
            carbsGrams: 100,
            fatGrams: 40,
            targetCaloriesKcal: targetCalories,
            targetProteinGrams: 150,
            source: .fitatuImport
        )
    )
}
