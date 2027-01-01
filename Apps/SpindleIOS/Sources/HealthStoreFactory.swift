import Foundation
import SpindleDomain
import SpindlePersistence
import SpindleSync

extension HealthStore {
    static func makeLive(
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping @Sendable () -> Date = Date.init
    ) -> HealthStore {
        let dataSource = makeLiveDataSource(calendar: calendar)
        let storage = makeLiveStorage()
        return HealthStore(
            dataSource: dataSource,
            repository: storage.health,
            calendar: calendar,
            now: now,
            initialAuthStatus: .notDetermined,
            initialBannerMessage: storage.problem,
            nutritionGoalRepository: NutritionGoalRepository(
                file: URL.applicationSupportDirectory.appending(path: "Spindle/imported-nutrition.json")
            ),
            foodRepository: storage.food,
            importedHealthRepository: ImportedHealthSnapshotRepository(
                file: URL.applicationSupportDirectory.appending(path: "Spindle/imported-health.json")
            ),
            sourceConnectionStore: FileHealthSourceConnectionStore(
                file: URL.applicationSupportDirectory.appending(path: "Spindle/source-connections.json")
            )
        )
    }

    #if DEBUG
        static func makeForScenario(_ scenario: AppLaunchScenario) -> HealthStore {
            let fakeSource = FakeHealthKitDataSource(
                initialStatus: scenario.initialAuthStatus,
                snapshots: scenario.initialSnapshots,
                simulatedError: scenario.simulatesTransientSyncError
                    ? .queryFailed("HealthKit sync paused")
                    : nil,
                clearErrorAfterFailure: scenario.simulatesTransientSyncError
            )
            return HealthStore(
                dataSource: fakeSource,
                repository: InMemoryHealthSnapshotRepository(),
                calendar: AppLaunchScenario.fixtureCalendar,
                now: { AppLaunchScenario.fixtureDate },
                initialAuthStatus: scenario.initialAuthStatus,
                initialImportedSnapshots: scenario.initialSnapshots,
                initialManualSnapshots: [],
                initialBannerMessage: scenario.bannerMessage,
                foodRepository: makeScenarioFoodRepository(),
                sourceConnectionStore: InMemoryHealthSourceConnectionStore(initialState: .connected),
                initialSourceConnections: .connected
            )
        }

        private static func makeScenarioFoodRepository() -> FoodRepository? {
            do {
                return try FoodRepository(
                    modelContainer: SpindleDatabase.makeDefaultContainer(inMemoryOnly: true)
                )
            } catch {
                return nil
            }
        }
    #endif

    private static func makeLiveDataSource(calendar: Calendar) -> any HealthDataSourceProtocol {
        #if canImport(HealthKit)
            AppleHealthKitDataSource(calendar: calendar)
        #else
            FakeHealthKitDataSource(initialStatus: .notAvailable)
        #endif
    }

    private struct LiveStorage {
        let health: any HealthSnapshotRepositoryProtocol
        var food: FoodRepository?
        var problem: String?
    }

    private static func makeLiveStorage() -> LiveStorage {
        do {
            let container = try SpindleDatabase.makeDefaultContainer()
            return LiveStorage(
                health: SwiftDataHealthSnapshotRepository(modelContainer: container),
                food: FoodRepository(modelContainer: container)
            )
        } catch {
            return LiveStorage(
                health: InMemoryHealthSnapshotRepository(),
                problem: "Spindle could not open its storage. Check-ins stay until you close the app."
            )
        }
    }
}
