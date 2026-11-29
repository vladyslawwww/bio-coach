#if canImport(HealthKit)
    import BioCoachDomain
    public import Foundation
    public import HealthKit

    /// Public seam abstracting HKHealthStore calls so tests exercise AppleHealthKitDataSource
    /// and production app composition without instantiating a live HKHealthStore.
    public protocol HealthKitBackendProtocol: Sendable {
        var isHealthDataAvailable: Bool { get }
        func authorizationRequestStatus(readTypes: Set<HKObjectType>) async throws
            -> HKAuthorizationRequestStatus
        func requestAuthorization(readTypes: Set<HKObjectType>) async throws
        func queryStepCount(start: Date, end: Date) async throws -> Double?
        func queryActiveEnergy(start: Date, end: Date) async throws -> Double?
        func querySleepSamples(wakeDayStart: Date, calendar: Calendar) async throws -> [SleepSampleInterval]
        func queryHeartMetrics(start: Date, end: Date) async throws -> HeartQueryOutput
        func queryNutritionSamples(start: Date, end: Date) async throws -> NutritionQueryOutput
    }

    struct LiveHealthKitBackend: HealthKitBackendProtocol {
        private let healthStore: HKHealthStore?

        init(healthStore: HKHealthStore? = nil) {
            if let healthStore {
                self.healthStore = healthStore
            } else if HKHealthStore.isHealthDataAvailable() {
                self.healthStore = HKHealthStore()
            } else {
                self.healthStore = nil
            }
        }

        var isHealthDataAvailable: Bool {
            healthStore != nil && HKHealthStore.isHealthDataAvailable()
        }

        func authorizationRequestStatus(
            readTypes: Set<HKObjectType>
        ) async throws -> HKAuthorizationRequestStatus {
            guard let healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            return try await healthStore.statusForAuthorizationRequest(toShare: [], read: readTypes)
        }

        func requestAuthorization(readTypes: Set<HKObjectType>) async throws {
            guard let healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            try await healthStore.requestAuthorization(toShare: [], read: readTypes)
        }

        func queryStepCount(start: Date, end: Date) async throws -> Double? {
            guard let healthStore else { return nil }
            return try await HealthKitSumQuery.querySum(
                quantityType: HKQuantityType(.stepCount),
                unit: .count(),
                start: start,
                end: end,
                healthStore: healthStore
            )
        }

        func queryActiveEnergy(start: Date, end: Date) async throws -> Double? {
            guard let healthStore else { return nil }
            return try await HealthKitSumQuery.querySum(
                quantityType: HKQuantityType(.activeEnergyBurned),
                unit: .kilocalorie(),
                start: start,
                end: end,
                healthStore: healthStore
            )
        }

        func querySleepSamples(wakeDayStart: Date, calendar: Calendar) async throws -> [SleepSampleInterval] {
            guard let healthStore else { return [] }
            return try await HealthKitSleepQuery.querySleepSamples(
                wakeDayStart: wakeDayStart,
                calendar: calendar,
                healthStore: healthStore
            )
        }

        func queryHeartMetrics(start: Date, end: Date) async throws -> HeartQueryOutput {
            guard let healthStore else { return HeartQueryOutput() }
            return await HealthKitHeartQuery.queryHeart(start: start, end: end, healthStore: healthStore)
        }

        func queryNutritionSamples(start: Date, end: Date) async throws -> NutritionQueryOutput {
            guard let healthStore else { return NutritionQueryOutput() }
            return await HealthKitNutritionQuery.queryNutritionSamples(
                start: start,
                end: end,
                healthStore: healthStore
            )
        }
    }
#endif
