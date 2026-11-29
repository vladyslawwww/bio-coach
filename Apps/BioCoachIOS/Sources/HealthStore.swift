import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

@Observable
@MainActor
final class HealthStore {
    var authStatus: HealthAuthorizationStatus
    private(set) var snapshots: [DailyHealthSnapshot]
    var bannerMessage: String?
    var isEditingCheckIn = false
    var isDeleted = false
    var manualMood = 3
    var manualEnergy = 3
    var manualStress = 3
    var manualCalories = 0
    var manualProtein = 0.0
    var manualCarbs = 0.0
    var manualFat = 0.0
    var savesNutrition = false

    private static let nutritionRepository = ImportedNutritionRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/imported-nutrition.json")
    )
    let dataSource: any HealthDataSourceProtocol
    let repository: (any HealthSnapshotRepositoryProtocol)?
    private let fixtureDay: Date?
    private let fixtureID: String?
    private var csvSnapshots: [DailyHealthSnapshot] = []
    var imported: [DailyHealthSnapshot] = []
    var local: [DailyHealthSnapshot] = []
    var deletedSnapshotBackup: DailyHealthSnapshot?

    var todaySnapshot: DailyHealthSnapshot? {
        snapshots.first { $0.id == dayId }
    }

    var day: Date {
        fixtureDay ?? Calendar.current.startOfDay(for: Date())
    }

    var dayId: String {
        fixtureID ?? Self.dayID(for: day)
    }

    init(scenario: AppLaunchScenario) {
        authStatus = scenario.initialAuthStatus
        snapshots = scenario.initialSnapshots
        bannerMessage = scenario.bannerMessage
        if scenario == .empty {
            fixtureDay = nil
            fixtureID = nil
            dataSource = AppleHealthKitDataSource()
            do {
                let container = try SwiftDataHealthSnapshotRepository.makeDefaultContainer()
                repository = SwiftDataHealthSnapshotRepository(modelContainer: container)
            } catch {
                repository = nil
                bannerMessage = "Local health history could not open."
            }
        } else {
            fixtureDay = scenario.initialSnapshots.first?.day ?? Date(timeIntervalSince1970: 1_760_000_000)
            fixtureID = scenario.initialSnapshots.first?.id ?? "2026-11-21"
            local = scenario.initialSnapshots
            repository = InMemoryHealthSnapshotRepository(initial: scenario.initialSnapshots)
            dataSource = FakeHealthKitDataSource(
                initialStatus: scenario.initialAuthStatus,
                snapshots: scenario.initialSnapshots
            )
            fillEditor(from: todaySnapshot)
        }
    }

    static func dayID(for date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: date)
    }

    func loadLocal() async {
        do {
            if fixtureDay == nil {
                csvSnapshots = try await Self.nutritionRepository.fetchAll()
            }
        } catch {
            bannerMessage = "Could not load Fitatu imports."
        }
        guard let repository else {
            updateSnapshots()
            return
        }
        do {
            local = try await repository.fetchAll()
            updateSnapshots()
            fillEditor(from: local.first { $0.id == dayId })
        } catch {
            bannerMessage = "Could not load saved health history."
        }
    }

    func importFitatu(_ days: [FitatuDailyNutrition]) async throws {
        let snapshots = days.map { $0.asDailyHealthSnapshot(timeZone: .current) }
        csvSnapshots = try await Self.nutritionRepository.replace(with: snapshots)
        updateSnapshots()
    }

    func undoFitatuImport() async throws {
        csvSnapshots = try await Self.nutritionRepository.undo()
        updateSnapshots()
    }

    func updateSnapshots() {
        snapshots = HealthSnapshotMerger().merge(imported + local + csvSnapshots)
    }
}
