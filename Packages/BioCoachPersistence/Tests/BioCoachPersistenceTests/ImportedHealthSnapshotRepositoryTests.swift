import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Test("Corrected HealthKit day replaces the prior value and survives reopen")
func correctedHealthKitDayPersists() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        if FileManager.default.fileExists(atPath: directory.path) {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
    }
    let file = directory.appending(path: "health.json")
    let original = healthDay(steps: 123)
    let corrected = healthDay(steps: 50)
    let first = ImportedHealthSnapshotRepository(file: file)

    try await first.replace(with: [original], for: .appleHealth)
    try await first.replace(with: [corrected], for: .appleHealth)

    let reopened = ImportedHealthSnapshotRepository(file: file)
    #expect(try await reopened.fetchAll(for: .appleHealth) == [corrected])
}

@Test("Removing one imported provenance keeps the other provenance")
func removalIsScopedToImportedProvenance() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        if FileManager.default.fileExists(atPath: directory.path) {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
    }
    let repo = ImportedHealthSnapshotRepository(file: directory.appending(path: "health.json"))
    let apple = healthDay(steps: 123)
    let fitatu = nutritionDay(source: .fitatuViaHealthKit)

    try await repo.replace(with: [apple], for: .appleHealth)
    try await repo.replace(with: [fitatu], for: .fitatuViaHealthKit)
    try await repo.removeAll(for: .appleHealth)

    #expect(try await repo.fetchAll(for: .appleHealth).isEmpty)
    #expect(try await repo.fetchAll(for: .fitatuViaHealthKit) == [fitatu])
}

@Test("Removing Fitatu HealthKit records keeps Apple Health history")
func fitatuRemovalKeepsAppleHealth() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        if FileManager.default.fileExists(atPath: directory.path) {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
    }
    let repo = ImportedHealthSnapshotRepository(file: directory.appending(path: "health.json"))
    let apple = healthDay(steps: 123)
    let fitatu = nutritionDay(source: .fitatuViaHealthKit)

    try await repo.replace(with: [apple], for: .appleHealth)
    try await repo.replace(with: [fitatu], for: .fitatuViaHealthKit)
    try await repo.removeAll(for: .fitatuViaHealthKit)

    #expect(try await repo.fetchAll(for: .appleHealth) == [apple])
    #expect(try await repo.fetchAll(for: .fitatuViaHealthKit).isEmpty)
}

private func healthDay(steps: Int) -> DailyHealthSnapshot {
    DailyHealthSnapshot(
        id: "2026-11-29",
        day: Date(timeIntervalSince1970: 1_795_910_400),
        steps: steps,
        activeEnergyKcal: 200,
        hasMeasuredSteps: true,
        hasMeasuredActiveEnergy: true
    )
}

private func nutritionDay(source: DataSourceKind) -> DailyHealthSnapshot {
    DailyHealthSnapshot(
        id: "2026-11-29",
        day: Date(timeIntervalSince1970: 1_795_910_400),
        steps: 0,
        activeEnergyKcal: 0,
        nutrition: DailyNutrition(
            caloriesKcal: 1800,
            proteinGrams: 100,
            carbsGrams: 200,
            fatGrams: 50,
            targetCaloriesKcal: 2200,
            targetProteinGrams: 150,
            source: source
        )
    )
}
