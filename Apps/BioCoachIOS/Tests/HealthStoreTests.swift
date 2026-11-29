import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: Drive BioCoachIOS HealthStore and AppLaunchScenario transitions directly in unit tests
@testable import BioCoachIOS

@Suite("BioCoachIOS HealthStore Behavioral Flows")
@MainActor
struct HealthStoreTests {
    @Test("AC-1, AC-2: Production launch has no fake scenario and reloads saved SwiftData check-ins")
    func productionLaunchAndSwiftDataRelaunchReload() async throws {
        #expect(AppLaunchScenario.current(arguments: ["BioCoachIOS"]) == nil)
        let parsed = AppLaunchScenario.current(
            arguments: ["BioCoachIOS", "--biocoach-scenario", "healthPopulated"]
        )
        #expect(parsed == .healthPopulated)

        let storeURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("biocoach-ios-relaunch-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: storeURL) }

        let calendar = try makeCalendar("America/Los_Angeles")
        let fixedInstant = Date(timeIntervalSince1970: 1_760_068_800)

        let store1 = try makeFileStore(url: storeURL, calendar: calendar, now: fixedInstant)
        await store1.loadOnAppear()
        #expect(store1.currentDayId == "2025-10-09")
        #expect(store1.todaySnapshot == nil)

        store1.draft = makeManualDraft(mood: 5, calories: "2150")
        await store1.saveCheckIn()
        try assertManualSnapshotWithoutFabricatedHealthKit(store1.todaySnapshot)

        let store2 = try makeFileStore(url: storeURL, calendar: calendar, now: fixedInstant)
        await store2.loadOnAppear()
        #expect(store2.hasSavedManualCheckIn)
        #expect(store2.todaySnapshot?.mood?.moodScore == 5)
        #expect(store2.todaySnapshot?.nutrition?.caloriesKcal == 2150)
        #expect(store2.draft.caloriesText == "2150")
        #expect(store2.draft.proteinText == "162")
        #expect(store2.draft.carbsText == "225")
        #expect(store2.draft.fatText == "68")
    }

    @Test("AC-2: Edit and cancel revert unsaved drafts while keeping imported and manual data aligned")
    func editAndCancelDraftConsistency() async {
        let imported = AppLaunchScenario.sampleImportedHealthSnapshot()
        let (store, _) = makeImportedStore(imported: imported)
        await store.loadOnAppear()

        store.draft = makeManualDraft(mood: 4, calories: "2000")
        await store.saveCheckIn()
        #expect(store.hasSavedManualCheckIn)
        #expect(store.snapshots.first { $0.id == imported.id }?.mood?.moodScore == 4)
        #expect(store.todaySnapshot?.nutrition?.source == .fitatuViaHealthKit)

        store.startEditing()
        store.draft.mood = 1
        store.draft.caloriesText = "9999"
        store.cancelEditing()
        #expect(!store.isEditingCheckIn)
        #expect(store.draft.mood == 4)
        #expect(store.draft.caloriesText == "2000")

        store.startEditing()
        store.draft.mood = 5
        store.draft.caloriesText = "2400"
        await store.saveCheckIn()
        #expect(store.todayManualRecord?.mood?.moodScore == 5)
        #expect(store.todayManualRecord?.nutrition?.caloriesKcal == 2400)
        #expect(store.snapshots.first { $0.id == imported.id }?.mood?.moodScore == 5)
    }

    @Test("AC-2, AC-3: Delete removes only manual record, preserves imported metrics, and supports undo")
    func deletePreservesImportedMetricsAndUndoRestores() async throws {
        let imported = AppLaunchScenario.sampleImportedHealthSnapshot()
        let (store, repo) = makeImportedStore(imported: imported)
        await store.loadOnAppear()

        store.draft = makeManualDraft(mood: 5, calories: "2400")
        await store.saveCheckIn()

        await store.deleteCheckIn()
        #expect(store.isDeleted)
        #expect(!store.hasSavedManualCheckIn)
        #expect(store.todaySnapshot?.steps == 9200)
        #expect(store.todaySnapshot?.nutrition?.source == .fitatuViaHealthKit)
        #expect(store.todaySnapshot?.mood == nil)
        #expect(store.snapshots.first { $0.id == imported.id }?.mood == nil)
        #expect(try await repo.fetch(id: imported.id) == nil)

        await store.reload()
        #expect(store.todaySnapshot?.steps == 9200)
        #expect(store.todaySnapshot?.mood == nil)

        await store.undoDelete()
        #expect(!store.isDeleted)
        #expect(store.hasSavedManualCheckIn)
        #expect(store.todaySnapshot?.mood?.moodScore == 5)
        #expect(store.todayManualRecord?.nutrition?.caloriesKcal == 2400)
        #expect(try await repo.fetch(id: imported.id)?.mood?.moodScore == 5)
    }

    @Test("AC-3: All health launch scenarios match Feature Map states and transitions")
    func healthScenarioFeatureMapTransitions() async {
        let permStore = HealthStore.makeForScenario(.healthPermissionNotDetermined)
        await permStore.loadOnAppear()
        #expect(permStore.authStatus == .notDetermined)
        #expect(permStore.todaySnapshot == nil)
        await permStore.requestAuthorization()
        #expect(permStore.authStatus == .requestCompleted)
        #expect(permStore.todaySnapshot?.nutrition?.source == .fitatuViaHealthKit)
        #expect(!permStore.hasSavedManualCheckIn)

        let errStore = HealthStore.makeForScenario(.healthError)
        await errStore.loadOnAppear()
        #expect(errStore.isShowingRetryBanner)
        await errStore.retrySync()
        #expect(!errStore.isShowingRetryBanner)
        #expect(errStore.todaySnapshot?.nutrition?.source == .fitatuViaHealthKit)
        #expect(!errStore.hasSavedManualCheckIn)

        let popStore = HealthStore.makeForScenario(.healthPopulated)
        await popStore.loadOnAppear()
        #expect(!popStore.hasSavedManualCheckIn)
        await popStore.saveCheckIn()
        await popStore.deleteCheckIn()
        #expect(popStore.isDeleted)
        #expect(popStore.todaySnapshot?.nutrition?.source == .fitatuViaHealthKit)
        await popStore.undoDelete()
        #expect(!popStore.isDeleted)

        let offStore = HealthStore.makeForScenario(.healthOffline)
        await offStore.loadOnAppear()
        #expect(offStore.bannerMessage != nil)
        #expect(!offStore.hasSavedManualCheckIn)
        await offStore.saveCheckIn()
        await offStore.deleteCheckIn()
        #expect(offStore.isDeleted)
        #expect(offStore.todaySnapshot?.nutrition?.source == .fitatuViaHealthKit)
    }

    private func makeCalendar(_ identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: identifier))
        return calendar
    }

    private func makeFileStore(
        url: URL,
        calendar: Calendar,
        now: Date
    ) throws -> HealthStore {
        let container = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: url)
        let repo = SwiftDataHealthSnapshotRepository(modelContainer: container)
        let source = FakeHealthKitDataSource(initialStatus: .sharingDenied)
        return HealthStore(dataSource: source, repository: repo, calendar: calendar, now: { now })
    }

    private func makeImportedStore(
        imported: DailyHealthSnapshot
    ) -> (HealthStore, InMemoryHealthSnapshotRepository) {
        let source = FakeHealthKitDataSource(initialStatus: .requestCompleted, snapshots: [imported])
        let repo = InMemoryHealthSnapshotRepository()
        let store = HealthStore(
            dataSource: source,
            repository: repo,
            calendar: AppLaunchScenario.fixtureCalendar,
            now: { AppLaunchScenario.fixtureDate }
        )
        return (store, repo)
    }

    private func makeManualDraft(mood: Int, calories: String) -> HealthCheckInDraft {
        HealthCheckInDraft(
            mood: mood,
            energy: 4,
            stress: 2,
            caloriesText: calories,
            proteinText: "162",
            carbsText: "225",
            fatText: "68"
        )
    }

    private func assertManualSnapshotWithoutFabricatedHealthKit(_ snapshot: DailyHealthSnapshot?) throws {
        let saved = try #require(snapshot)
        #expect(saved.id == "2025-10-09")
        #expect(saved.measuredSteps == nil)
        #expect(saved.measuredActiveEnergyKcal == nil)
        #expect(saved.sleep == nil)
        #expect(saved.heart == nil)
        #expect(saved.nutrition?.source == .manualEntry)
        #expect(saved.nutrition?.caloriesKcal == 2150)
        #expect(saved.nutrition?.proteinGrams == 162)
        #expect(saved.nutrition?.carbsGrams == 225)
        #expect(saved.nutrition?.fatGrams == 68)
    }
}
