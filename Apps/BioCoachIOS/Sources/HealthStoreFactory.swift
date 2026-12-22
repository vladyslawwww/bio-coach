import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension HealthStore {
    static func makeLive(
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping @Sendable () -> Date = Date.init
    ) -> HealthStore {
        let dataSource = makeLiveDataSource(calendar: calendar)
        let (repository, storageErrorBanner) = makeLiveRepository()
        return HealthStore(
            dataSource: dataSource,
            repository: repository,
            calendar: calendar,
            now: now,
            initialAuthStatus: .notDetermined,
            initialBannerMessage: storageErrorBanner,
            nutritionRepository: ImportedNutritionRepository(
                file: URL.applicationSupportDirectory.appending(path: "BioCoach/imported-nutrition.json")
            ),
            importedHealthRepository: ImportedHealthSnapshotRepository(
                file: URL.applicationSupportDirectory.appending(path: "BioCoach/imported-health.json")
            ),
            sourceConnectionStore: FileHealthSourceConnectionStore(
                file: URL.applicationSupportDirectory.appending(path: "BioCoach/source-connections.json")
            ),
            workoutDeletionTombstones: FileWorkoutDeletionTombstoneRepository(
                file: URL.applicationSupportDirectory.appending(path: "BioCoach/deleted-workouts.json")
            )
        )
    }

    #if DEBUG
        static func makeForScenario(_ scenario: AppLaunchScenario) -> HealthStore {
            let fakeSource = FakeHealthKitDataSource(
                initialStatus: scenario.initialAuthStatus,
                snapshots: scenario.stagedHealthKitSnapshots,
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
                nutritionRepository: scenario == .releaseProof
                    ? ImportedNutritionRepository(file: nil)
                    : nil,
                sourceConnectionStore: InMemoryHealthSourceConnectionStore(
                    initialState: scenario == .intakeSourcesMissing || scenario == .intakeSourcesDenied
                        ? HealthSourceConnectionState(disconnectedSources: [.fitatu])
                        : .connected
                ),
                initialSourceConnections: scenario == .intakeSourcesMissing || scenario ==
                    .intakeSourcesDenied
                    ? HealthSourceConnectionState(disconnectedSources: [.fitatu])
                    : .connected
            )
        }
    #endif

    private static func makeLiveDataSource(calendar: Calendar) -> any HealthDataSourceProtocol {
        #if canImport(HealthKit)
            AppleHealthKitDataSource(calendar: calendar)
        #else
            FakeHealthKitDataSource(initialStatus: .notAvailable)
        #endif
    }

    private static func makeLiveRepository() -> (any HealthSnapshotRepositoryProtocol, String?) {
        #if canImport(SwiftData)
            do {
                let container = try SwiftDataHealthSnapshotRepository.makeDefaultContainer()
                return (SwiftDataHealthSnapshotRepository(modelContainer: container), nil)
            } catch {
                return (
                    InMemoryHealthSnapshotRepository(),
                    "Local storage unavailable. Check-ins stay in memory for this session."
                )
            }
        #else
            return (InMemoryHealthSnapshotRepository(), nil)
        #endif
    }
}
