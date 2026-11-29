import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension HealthStore {
    static func makeForLaunch(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        calendar: Calendar = .current,
        locale: Locale = .current,
        now: @escaping @Sendable () -> Date = Date.init,
        storeURL: URL? = nil,
        healthKitBackend: (any HealthKitBackendProtocol)? = nil
    ) -> HealthStore {
        makeForLaunch(
            scenario: AppLaunchScenario.current(arguments: arguments),
            calendar: calendar,
            locale: locale,
            now: now,
            storeURL: storeURL,
            healthKitBackend: healthKitBackend
        )
    }

    static func makeForLaunch(
        scenario: AppLaunchScenario?,
        calendar: Calendar = .current,
        locale: Locale = .current,
        now: @escaping @Sendable () -> Date = Date.init,
        storeURL: URL? = nil,
        healthKitBackend: (any HealthKitBackendProtocol)? = nil
    ) -> HealthStore {
        #if DEBUG
            if let scenario {
                return makeForScenario(scenario)
            }
        #endif
        return makeLive(
            calendar: calendar,
            locale: locale,
            now: now,
            storeURL: storeURL,
            healthKitBackend: healthKitBackend
        )
    }

    static func makeLive(
        calendar: Calendar = .current,
        locale: Locale = .current,
        now: @escaping @Sendable () -> Date = Date.init,
        storeURL: URL? = nil,
        healthKitBackend: (any HealthKitBackendProtocol)? = nil
    ) -> HealthStore {
        let dataSource = makeLiveDataSource(calendar: calendar, backend: healthKitBackend)
        let (repository, storageErrorBanner) = makeLiveRepository(storeURL: storeURL)
        return HealthStore(
            dataSource: dataSource,
            repository: repository,
            calendar: calendar,
            locale: locale,
            now: now,
            initialAuthStatus: .notDetermined,
            initialBannerMessage: storageErrorBanner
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
                initialBannerMessage: scenario.bannerMessage
            )
        }
    #endif

    private static func makeLiveDataSource(
        calendar: Calendar,
        backend: (any HealthKitBackendProtocol)?
    ) -> any HealthDataSourceProtocol {
        #if canImport(HealthKit)
            if let backend {
                return AppleHealthKitDataSource(backend: backend, calendar: calendar)
            }
            return AppleHealthKitDataSource(calendar: calendar)
        #else
            FakeHealthKitDataSource(initialStatus: .notAvailable)
        #endif
    }

    private static func makeLiveRepository(
        storeURL: URL?
    ) -> (any HealthSnapshotRepositoryProtocol, String?) {
        #if canImport(SwiftData)
            do {
                let container = if let storeURL {
                    try SwiftDataHealthSnapshotRepository.makeFileContainer(at: storeURL)
                } else {
                    try SwiftDataHealthSnapshotRepository.makeDefaultContainer()
                }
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
