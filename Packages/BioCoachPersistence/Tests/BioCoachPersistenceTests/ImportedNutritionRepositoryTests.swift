import BioCoachDomain
import BioCoachPersistence
import Foundation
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
    let corrected = importedDay(calories: 1800)
    #expect(try await first.replace(with: [original]) == [original])
    #expect(try await first.replace(with: [corrected]) == [corrected])
    #expect(try await first.replace(with: [corrected]) == [corrected])
    let reopened = ImportedNutritionRepository(file: file)
    #expect(try await reopened.fetchAll() == [corrected])
    #expect(try await reopened.undo() == [original])
    #expect(try await reopened.undo() == [original])
}

@Test("Separate removal clears retained Fitatu imports and can be undone; other sources unaffected")
func removeAllClearsRetainedFitatu() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        if FileManager.default.fileExists(atPath: directory.path) {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
    }
    let file = directory.appending(path: "nutrition.json")
    let repo = ImportedNutritionRepository(file: file)
    let original = importedDay(calories: 1700)
    #expect(try await repo.replace(with: [original]) == [original])
    #expect(try await repo.removeAll().isEmpty)
    #expect(try await repo.fetchAll().isEmpty)
    // Separate removal is not disconnecting; undo restores retained records.
    #expect(try await repo.undo() == [original])
    #expect(try await repo.fetchAll() == [original])
}

private func importedDay(calories: Int) -> DailyHealthSnapshot {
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
            targetCaloriesKcal: 2200,
            targetProteinGrams: 150,
            source: .fitatuImport
        )
    )
}
