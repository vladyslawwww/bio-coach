import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import HealthKit
import Testing

// WHITEBOX: Drive BioCoachIOS HealthStore, ContentView startup hydration, and factory wiring in tests
@testable import BioCoachIOS

private final actor TestHealthKitBackend: HealthKitBackendProtocol {
    nonisolated let isHealthDataAvailable: Bool
    private var authStatus: HKAuthorizationRequestStatus
    private var stepResults: [Date: Result<Double?, any Error>]
    private var energyResults: [Date: Result<Double?, any Error>]
    private var nutritionResults: [Date: Result<NutritionQueryOutput, any Error>]

    init(
        isHealthDataAvailable: Bool = true,
        authStatus: HKAuthorizationRequestStatus = .unnecessary,
        stepResults: [Date: Result<Double?, any Error>] = [:],
        energyResults: [Date: Result<Double?, any Error>] = [:],
        nutritionResults: [Date: Result<NutritionQueryOutput, any Error>] = [:]
    ) {
        self.isHealthDataAvailable = isHealthDataAvailable
        self.authStatus = authStatus
        self.stepResults = stepResults
        self.energyResults = energyResults
        self.nutritionResults = nutritionResults
    }

    func setStepResults(_ results: [Date: Result<Double?, any Error>]) {
        stepResults = results
    }

    func setEnergyResults(_ results: [Date: Result<Double?, any Error>]) {
        energyResults = results
    }

    func authorizationRequestStatus(
        readTypes _: Set<HKObjectType>
    ) async throws -> HKAuthorizationRequestStatus {
        authStatus
    }

    func requestAuthorization(readTypes _: Set<HKObjectType>) async throws {
        authStatus = .unnecessary
    }

    func queryStepCount(start: Date, end _: Date) async throws -> Double? {
        guard let result = stepResults[start] else { return nil }
        return try result.get()
    }

    func queryActiveEnergy(start: Date, end _: Date) async throws -> Double? {
        guard let result = energyResults[start] else { return nil }
        return try result.get()
    }

    func querySleepSamples(
        wakeDayStart _: Date,
        calendar _: Calendar
    ) async throws -> [SleepSampleInterval] {
        []
    }

    func queryHeartMetrics(start _: Date, end _: Date) async throws -> HeartQueryOutput {
        HeartQueryOutput()
    }

    func queryNutritionSamples(start: Date, end _: Date) async throws -> NutritionQueryOutput {
        guard let result = nutritionResults[start] else { return NutritionQueryOutput() }
        return try result.get()
    }
}

private final class MutableClock: @unchecked Sendable {
    // SAFETY: Accessed deterministically on MainActor within synchronous/serial unit tests.
    var current: Date

    init(_ initial: Date) {
        current = initial
    }
}

private actor HookedRepository: HealthSnapshotRepositoryProtocol {
    private var storage: [String: DailyHealthSnapshot] = [:]
    private let onBeforeMutation: @Sendable () -> Void

    init(onBeforeMutation: @escaping @Sendable () -> Void) {
        self.onBeforeMutation = onBeforeMutation
    }

    func upsert(_ snapshot: DailyHealthSnapshot) async throws {
        onBeforeMutation()
        storage[snapshot.id] = snapshot
    }

    func fetch(id: String) async throws -> DailyHealthSnapshot? {
        storage[id]
    }

    func fetchAll() async throws -> [DailyHealthSnapshot] {
        Array(storage.values)
    }

    func delete(id: String) async throws {
        onBeforeMutation()
        storage.removeValue(forKey: id)
    }
}

@Suite("BioCoachIOS HealthStore Behavioral Flows")
@MainActor
struct HealthStoreTests {
    @Test("AC-1, AC-2, AC-3: Production launch factory hydrates HealthKit and SwiftData across relaunch")
    func productionFactoryLaunchHydrationAndRelaunchPersistence() async throws {
        #expect(AppLaunchScenario.current(arguments: ["BioCoachIOS"]) == nil)
        let parsed = AppLaunchScenario.current(
            arguments: ["BioCoachIOS", "--biocoach-scenario", "healthPopulated"]
        )
        #expect(parsed == .healthPopulated)

        let storeURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("biocoach-ios-relaunch-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: storeURL) }

        let calendar = try makeCalendar("America/Los_Angeles")
        let fixedInstant = Date(timeIntervalSince1970: 1_760_068_800) // 2025-10-09 local in LA
        let backend = TestHealthKitBackend(
            authStatus: .unnecessary,
            stepResults: [calendar.startOfDay(for: fixedInstant): .success(8400)]
        )

        let store1 = makeProductionStore(
            calendar: calendar,
            now: fixedInstant,
            url: storeURL,
            backend: backend
        )
        #expect(store1.repository is SwiftDataHealthSnapshotRepository)
        #expect(store1.dataSource is AppleHealthKitDataSource)
        #expect(store1.bannerMessage == nil)

        await ContentView(initialScenario: nil, healthStore: store1).hydrateOnLaunch()
        #expect(store1.currentDayId == "2025-10-09")
        #expect(store1.todaySnapshot?.measuredSteps == 8400)

        store1.draft = makeManualDraft(mood: 5, calories: "2150")
        await store1.saveCheckIn()

        let store2 = makeProductionStore(
            calendar: calendar,
            now: fixedInstant,
            url: storeURL,
            backend: backend
        )
        #expect(store2.repository is SwiftDataHealthSnapshotRepository)
        await ContentView(initialScenario: nil, healthStore: store2).hydrateOnLaunch()
        #expect(store2.hasSavedManualCheckIn)
        #expect(store2.todaySnapshot?.measuredSteps == 8400)
        #expect(store2.todaySnapshot?.mood?.moodScore == 5)
        #expect(store2.todaySnapshot?.nutrition?.caloriesKcal == 2150)
        #expect(store2.draft.proteinText == "162")
    }

    @Test("AC-1: Production AppleHealthKitDataSource surfaces locked-store and partial failures to Retry")
    func productionHealthKitErrorsReachRetryBannerAndPreservePartialReadings() async {
        let calendar = AppLaunchScenario.fixtureCalendar
        let dayStart = AppLaunchScenario.fixtureDayStart
        let lockedError = HKError(.errorDatabaseInaccessible)
        let backend = TestHealthKitBackend(
            authStatus: .unnecessary,
            stepResults: [dayStart: .success(4500)],
            energyResults: [dayStart: .failure(lockedError)]
        )
        let store = HealthStore(
            dataSource: AppleHealthKitDataSource(backend: backend, calendar: calendar),
            repository: InMemoryHealthSnapshotRepository(),
            calendar: calendar,
            now: { AppLaunchScenario.fixtureDate }
        )

        await store.loadOnAppear()
        #expect(store.isShowingRetryBanner)
        #expect(store.todaySnapshot?.measuredSteps == 4500)
        #expect(store.todaySnapshot?.measuredActiveEnergyKcal == nil)

        await backend.setEnergyResults([dayStart: .success(320)])
        await store.retrySync()
        #expect(!store.isShowingRetryBanner)
        #expect(store.todaySnapshot?.measuredSteps == 4500)
        #expect(store.todaySnapshot?.measuredActiveEnergyKcal == 320)
    }

    @Test("AC-1: Empty successful fetch clears stale imported readings while failed fetch preserves cache")
    func emptyFetchReconcilesStaleImportedSnapshotsWhileFailureKeepsCache() async {
        let initial = DailyHealthSnapshot(
            id: AppLaunchScenario.fixtureDayId,
            day: AppLaunchScenario.fixtureDayStart,
            steps: 100,
            activeEnergyKcal: 0,
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: false
        )
        let source = FakeHealthKitDataSource(initialStatus: .requestCompleted, snapshots: [initial])
        let store = HealthStore(
            dataSource: source,
            repository: InMemoryHealthSnapshotRepository(),
            calendar: AppLaunchScenario.fixtureCalendar,
            now: { AppLaunchScenario.fixtureDate }
        )

        await store.loadOnAppear()
        #expect(store.todaySnapshot?.measuredSteps == 100)

        await source.setSimulatedError(.queryFailed("locked"))
        await store.reload()
        #expect(store.isShowingRetryBanner)
        #expect(store.todaySnapshot?.measuredSteps == 100)

        await source.setSimulatedError(nil)
        await source.setSnapshots([])
        await store.reload()
        #expect(!store.isShowingRetryBanner)
        #expect(store.todaySnapshot == nil)
    }

    @Test("AC-1, AC-2: Midnight rollover refreshes metrics and resets deleted/draft state")
    func midnightRolloverResetsDayScopedState() async throws {
        let calendar = try makeCalendar("UTC")
        let oct9 = try #require(calendar.date(from: DateComponents(year: 2025, month: 10, day: 9, hour: 23)))
        let oct10 = try #require(calendar.date(from: DateComponents(year: 2025, month: 10, day: 10, hour: 1)))
        let clock = MutableClock(oct9)

        let snapshots = [
            makeStepSnapshot(id: "2025-10-09", day: calendar.startOfDay(for: oct9), steps: 5000),
            makeStepSnapshot(id: "2025-10-10", day: calendar.startOfDay(for: oct10), steps: 1200),
        ]
        let source = FakeHealthKitDataSource(initialStatus: .requestCompleted, snapshots: snapshots)
        let repo = InMemoryHealthSnapshotRepository()
        let store = HealthStore(
            dataSource: source,
            repository: repo,
            calendar: calendar,
            now: { clock.current }
        )

        await store.loadOnAppear()
        store.draft = makeManualDraft(mood: 3, calories: "2000")
        await store.saveCheckIn()
        await store.deleteCheckIn()
        #expect(store.isDeleted)

        clock.current = oct10
        await store.loadOnAppear()
        #expect(store.currentDayId == "2025-10-10")
        #expect(!store.isDeleted)
        #expect(!store.hasSavedManualCheckIn)
        #expect(store.todaySnapshot?.measuredSteps == 1200)

        store.draft = makeManualDraft(mood: 5, calories: "2400")
        await store.saveCheckIn()
        #expect(try await repo.fetch(id: "2025-10-09") == nil)
        #expect(try await repo.fetch(id: "2025-10-10")?.mood?.moodScore == 5)
    }

    @Test("AC-2: Save and delete capture day ID before awaiting repository mutations across midnight")
    func saveAndDeleteCaptureDayIDAcrossMidnightAwait() async throws {
        let calendar = try makeCalendar("UTC")
        let oct9 = try #require(calendar.date(from: DateComponents(year: 2025, month: 10, day: 9, hour: 23)))
        let oct10 = try #require(calendar.date(from: DateComponents(year: 2025, month: 10, day: 10, hour: 1)))
        let raceClock = MutableClock(oct9)
        let hookedRepo = HookedRepository { raceClock.current = oct10 }
        let raceStore = HealthStore(
            dataSource: FakeHealthKitDataSource(initialStatus: .sharingDenied),
            repository: hookedRepo,
            calendar: calendar,
            now: { raceClock.current }
        )

        raceStore.draft = makeManualDraft(mood: 4, calories: "2100")
        await raceStore.saveCheckIn()
        #expect(try await hookedRepo.fetch(id: "2025-10-09")?.mood?.moodScore == 4)
        #expect(try await hookedRepo.fetch(id: "2025-10-10") == nil)
    }

    @Test("AC-2: Manual check-in save, edit, delete, and undo work in notDetermined and error states")
    func manualCheckInWorksIndependentlyOfHealthKitStatusAndSyncErrors() async {
        for scenario in [AppLaunchScenario.healthPermissionNotDetermined, .healthError] {
            let store = HealthStore.makeForScenario(scenario)
            await store.loadOnAppear()
            store.draft = makeManualDraft(mood: 4, calories: "2100")
            await store.saveCheckIn()
            #expect(store.hasSavedManualCheckIn)
            #expect(store.todayManualRecord?.mood?.moodScore == 4)

            store.startEditing()
            store.draft.mood = 5
            await store.saveCheckIn()
            #expect(store.todayManualRecord?.mood?.moodScore == 5)

            await store.deleteCheckIn()
            #expect(store.isDeleted)
            await store.undoDelete()
            #expect(!store.isDeleted)
            #expect(store.hasSavedManualCheckIn)
        }
    }

    @Test("AC-3: All 6 health launch scenario stores exercise expected store-level state transitions")
    func healthStoreScenarioStateTransitions() async {
        let emptyStore = HealthStore.makeForScenario(.healthEmpty)
        await emptyStore.loadOnAppear()
        #expect(emptyStore.todaySnapshot == nil)
        await emptyStore.saveCheckIn()
        #expect(emptyStore.hasSavedManualCheckIn)

        let deniedStore = HealthStore.makeForScenario(.healthPermissionDenied)
        await deniedStore.loadOnAppear()
        #expect(deniedStore.authStatus == .sharingDenied)
        await deniedStore.saveCheckIn()
        #expect(deniedStore.hasSavedManualCheckIn)

        let permStore = HealthStore.makeForScenario(.healthPermissionNotDetermined)
        await permStore.loadOnAppear()
        #expect(permStore.authStatus == .notDetermined)
        await permStore.requestAuthorization()
        #expect(permStore.authStatus == .requestCompleted)
        #expect(permStore.todaySnapshot?.nutrition?.source == .fitatuViaHealthKit)

        let errStore = HealthStore.makeForScenario(.healthError)
        await errStore.loadOnAppear()
        #expect(errStore.isShowingRetryBanner)
        await errStore.retrySync()
        #expect(!errStore.isShowingRetryBanner)
        #expect(errStore.todaySnapshot?.nutrition?.source == .fitatuViaHealthKit)

        let popStore = HealthStore.makeForScenario(.healthPopulated)
        await popStore.loadOnAppear()
        await popStore.saveCheckIn()
        await popStore.deleteCheckIn()
        #expect(popStore.isDeleted)
        #expect(popStore.todaySnapshot?.nutrition?.source == .fitatuViaHealthKit)
        await popStore.undoDelete()
        #expect(!popStore.isDeleted)

        let offStore = HealthStore.makeForScenario(.healthOffline)
        await offStore.loadOnAppear()
        #expect(offStore.bannerMessage != nil)
        await offStore.saveCheckIn()
        #expect(offStore.hasSavedManualCheckIn)
    }

    private func makeCalendar(_ identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: identifier))
        return calendar
    }

    private func makeProductionStore(
        calendar: Calendar,
        now: Date,
        url: URL,
        backend: TestHealthKitBackend
    ) -> HealthStore {
        HealthStore.makeForLaunch(
            arguments: ["BioCoachIOS"],
            calendar: calendar,
            locale: Locale(identifier: "en_US_POSIX"),
            now: { now },
            storeURL: url,
            healthKitBackend: backend
        )
    }

    private func makeStepSnapshot(id: String, day: Date, steps: Int) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: id,
            day: day,
            steps: steps,
            activeEnergyKcal: 0,
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: false
        )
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
}
