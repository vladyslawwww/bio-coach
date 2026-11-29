#if canImport(HealthKit)
    public import BioCoachDomain
    public import Foundation
    public import HealthKit

    /// Production Apple HealthKit data source querying steps, energy, sleep, heart metrics, and Fitatu
    /// nutrition.
    public actor AppleHealthKitDataSource: HealthDataSourceProtocol {
        public let sourceKind: DataSourceKind = .appleHealth
        let backend: any HealthKitBackendProtocol
        let calendar: Calendar

        static var readTypes: Set<HKObjectType> {
            [
                HKQuantityType(.stepCount),
                HKQuantityType(.activeEnergyBurned),
                HKCategoryType(.sleepAnalysis),
                HKQuantityType(.restingHeartRate),
                HKQuantityType(.heartRateVariabilitySDNN),
                HKQuantityType(.dietaryEnergyConsumed),
                HKQuantityType(.dietaryProtein),
                HKQuantityType(.dietaryCarbohydrates),
                HKQuantityType(.dietaryFatTotal),
            ]
        }

        public init(healthStore: HKHealthStore? = nil, calendar: Calendar = .current) {
            backend = LiveHealthKitBackend(healthStore: healthStore)
            self.calendar = calendar
        }

        public init(backend: any HealthKitBackendProtocol, calendar: Calendar = .current) {
            self.backend = backend
            self.calendar = calendar
        }

        public func authorizationStatus() async -> HealthAuthorizationStatus {
            guard backend.isHealthDataAvailable else {
                return .notAvailable
            }
            do {
                return try await Self.mapAuthorizationStatus(
                    backend.authorizationRequestStatus(readTypes: Self.readTypes)
                )
            } catch {
                return .notDetermined
            }
        }

        public func requestAuthorization() async throws -> HealthAuthorizationStatus {
            guard backend.isHealthDataAvailable else {
                return .notAvailable
            }
            try await backend.requestAuthorization(readTypes: Self.readTypes)
            return await authorizationStatus()
        }

        public func fetchSnapshots(
            from startDate: Date,
            to endDate: Date
        ) async throws -> [DailyHealthSnapshot] {
            guard backend.isHealthDataAvailable else {
                return []
            }
            var snapshots: [DailyHealthSnapshot] = []
            var failures: [String] = []
            for window in dayWindows(from: startDate, to: endDate) {
                let outcome = await queryDay(
                    dayId: window.dayId,
                    dayStart: window.start,
                    dayEnd: window.end
                )
                if let snapshot = outcome.snapshot {
                    snapshots.append(snapshot)
                }
                failures.append(contentsOf: outcome.failures)
            }
            try throwIfFailed(failures: failures, snapshots: snapshots)
            return snapshots
        }

        private struct DayWindow {
            let dayId: String
            let start: Date
            let end: Date
        }

        private func dayWindows(from startDate: Date, to endDate: Date) -> [DayWindow] {
            var currentDayStart = calendar.startOfDay(for: startDate)
            let lastDayStart = calendar.startOfDay(for: endDate)
            var windows: [DayWindow] = []
            while currentDayStart <= lastDayStart {
                guard let nextDayStart = calendar.date(byAdding: .day, value: 1, to: currentDayStart) else {
                    break
                }
                let dayId = DailyHealthSnapshot.dayIdentifier(for: currentDayStart, calendar: calendar)
                windows.append(DayWindow(dayId: dayId, start: currentDayStart, end: nextDayStart))
                currentDayStart = nextDayStart
            }
            return windows
        }

        private func throwIfFailed(failures: [String], snapshots: [DailyHealthSnapshot]) throws {
            guard let firstFailure = failures.first else {
                return
            }
            guard !snapshots.isEmpty else {
                throw HealthSyncError.queryFailed(firstFailure)
            }
            throw HealthSyncError.partialSyncFailed(snapshots: snapshots, message: firstFailure)
        }

        private static func mapAuthorizationStatus(
            _ status: HKAuthorizationRequestStatus
        ) -> HealthAuthorizationStatus {
            switch status {
            case .unnecessary: .requestCompleted
            case .shouldRequest, .unknown: .notDetermined
            @unknown default: .notDetermined
            }
        }
    }
#endif
