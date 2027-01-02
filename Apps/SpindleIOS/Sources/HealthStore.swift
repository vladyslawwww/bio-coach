import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
import SpindleSync
import SwiftUI

@Observable
@MainActor
final class HealthStore {
    var authStatus: HealthAuthorizationStatus
    var snapshots: [DailyHealthSnapshot] = []
    var todaySnapshot: DailyHealthSnapshot?
    var bannerMessage: String?
    var draft: HealthCheckInDraft

    let dataSource: any HealthDataSourceProtocol
    let repository: any HealthSnapshotRepositoryProtocol
    let calendar: Calendar
    let now: @Sendable () -> Date

    var importedByDayId: [String: DailyHealthSnapshot]
    var fitatuHealthKitByDayId: [String: DailyHealthSnapshot] = [:]
    var manualByDayId: [String: DailyHealthSnapshot]
    let nutritionGoalRepository: NutritionGoalRepository?
    let foodRepository: FoodRepository?
    let productLookup: OpenFoodFactsClient
    let importedHealthRepository: ImportedHealthSnapshotRepository?
    /// Kept until the app closes, so the last import can be undone.
    var lastFoodImport: FoodImportReceipt?
    /// The log exists but could not be read, which is not the same as an empty day.
    var isFoodLogUnreadable = false
    /// Products, loose foods and dishes logged or saved before.
    var foods: [Food] = []
    /// Everything ever logged, in no order.
    var foodEntries: [FoodEntry] = []
    var recentFoods: [RecentFood] = []
    /// One snapshot per day with food entries.
    var foodDays: [DailyHealthSnapshot] = []
    /// Ingredients of a dish being cooked. Kept while the app is open, so leaving the kitchen loses nothing.
    var dishIngredients: [FoodEntry] = []
    var nutritionDailyGoals: NutritionDailyTarget?
    /// False until the saved food goals were read once.
    var hasLoadedFoodGoals = false
    var nutritionAgreement: NutritionTargetAgreement?
    var hasLoadedInitialData = false
    @ObservationIgnored var initialLoadTask: Task<Void, Never>?

    var canRefreshAppleHealth: Bool {
        hasLoadedInitialData && authStatus.canQueryHealthData && sourceConnections.shouldFetchAppleHealth
    }

    var healthFetchGeneration = HealthSyncGeneration()
    var appleHealthBackgroundDelivery: Bool? {
        guard hasLoadedInitialData else { return nil }
        if !sourceConnections.isConnected(.appleHealth) {
            return false
        }
        return authStatus.canQueryHealthData ? true : nil
    }

    /// App-level source connection state. Disconnecting stops new sync; retained records are preserved.
    var sourceConnections: HealthSourceConnectionState
    let sourceConnectionStore: any HealthSourceConnectionStoreProtocol

    init(
        dataSource: any HealthDataSourceProtocol,
        repository: any HealthSnapshotRepositoryProtocol,
        calendar: Calendar = .current,
        now: @escaping @Sendable () -> Date = Date.init,
        initialAuthStatus: HealthAuthorizationStatus = .notDetermined,
        initialImportedSnapshots: [DailyHealthSnapshot] = [],
        initialManualSnapshots: [DailyHealthSnapshot] = [],
        initialBannerMessage: String? = nil,
        nutritionGoalRepository: NutritionGoalRepository? = nil,
        foodRepository: FoodRepository? = nil,
        productLookup: OpenFoodFactsClient = .live,
        importedHealthRepository: ImportedHealthSnapshotRepository? = nil,
        sourceConnectionStore: any HealthSourceConnectionStoreProtocol =
            InMemoryHealthSourceConnectionStore(),
        initialSourceConnections: HealthSourceConnectionState = .connected
    ) {
        self.dataSource = dataSource
        self.repository = repository
        self.calendar = calendar
        self.now = now
        self.nutritionGoalRepository = nutritionGoalRepository
        self.foodRepository = foodRepository
        self.productLookup = productLookup
        self.importedHealthRepository = importedHealthRepository
        authStatus = initialAuthStatus
        bannerMessage = initialBannerMessage
        importedByDayId = Dictionary(uniqueKeysWithValues: initialImportedSnapshots.map { ($0.id, $0) })
        manualByDayId = Dictionary(uniqueKeysWithValues: initialManualSnapshots.map { ($0.id, $0) })
        self.sourceConnectionStore = sourceConnectionStore
        sourceConnections = initialSourceConnections
        draft = HealthCheckInDraft()
        rebuildSnapshots()
        syncDraftFromPersistedManual()
    }

    /// Number of retained imported records for a source (not manual check-ins).
    @discardableResult
    func saveCheckIn() async -> Bool {
        let manualRecord = draft.makeManualSnapshot(
            id: currentDayId,
            day: currentDayStart,
            target: todayNutritionTarget
        )
        do {
            try await repository.upsert(manualRecord)
            manualByDayId[manualRecord.id] = manualRecord
            rebuildSnapshots()
            syncDraftFromPersistedManual()
            return true
        } catch {
            bannerMessage = "Could not save check-in."
            return false
        }
    }

    @discardableResult
    func restoreManualCheckIn(dayID: String, previous: DailyHealthSnapshot?) async -> Bool {
        do {
            if let previous {
                try await repository.upsert(previous)
                manualByDayId[dayID] = previous
            } else {
                try await repository.delete(id: dayID)
                manualByDayId.removeValue(forKey: dayID)
            }
            rebuildSnapshots()
            syncDraftFromPersistedManual()
            return true
        } catch {
            bannerMessage = "Could not restore check-in."
            return false
        }
    }
}
