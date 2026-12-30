#if canImport(HealthKit)
    public import BioCoachDomain
    public import Foundation
    public import HealthKit

    /// Production Apple HealthKit data source querying steps, energy, sleep, heart metrics, and Fitatu
    /// nutrition.
    public actor AppleHealthKitDataSource: HealthDataSourceProtocol, HealthWorkoutDeletionSourceProtocol {
        public let sourceKind: DataSourceKind = .appleHealth
        nonisolated let backend: any HealthKitBackendProtocol
        let calendar: Calendar

        static var readTypes: Set<HKObjectType> {
            [
                HKObjectType.workoutType(),
                HKQuantityType(.stepCount),
                HKQuantityType(.activeEnergyBurned),
                HKCategoryType(.sleepAnalysis),
                HKQuantityType(.restingHeartRate),
                HKQuantityType(.heartRateVariabilitySDNN),
                HKQuantityType(.bodyMass),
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

        init(backend: any HealthKitBackendProtocol, calendar: Calendar = .current) {
            self.backend = backend
            self.calendar = calendar
        }

        public func authorizationStatus() async -> HealthAuthorizationStatus {
            guard backend.isHealthDataAvailable else {
                return .notAvailable
            }
            do {
                let status = try await backend.authorizationRequestStatus(readTypes: Self.readTypes)
                switch status {
                case .unnecessary:
                    return .requestCompleted
                case .shouldRequest, .unknown:
                    return .notDetermined
                @unknown default:
                    return .notDetermined
                }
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
    }
#endif
