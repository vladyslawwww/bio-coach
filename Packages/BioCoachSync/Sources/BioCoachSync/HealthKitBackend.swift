#if canImport(HealthKit)
    import BioCoachDomain
    import Foundation
    import HealthKit

    /// Internal seam abstracting HKHealthStore calls so unit tests exercise AppleHealthKitDataSource
    /// behavior without instantiating a live HKHealthStore.
    protocol HealthKitBackendProtocol: Sendable {
        var isHealthDataAvailable: Bool { get }
        func authorizationRequestStatus(readTypes: Set<HKObjectType>) async throws
            -> HKAuthorizationRequestStatus
        func requestAuthorization(readTypes: Set<HKObjectType>) async throws
        func queryStepCount(start: Date, end: Date) async throws -> Double?
        func queryActiveEnergy(start: Date, end: Date) async throws -> Double?
        func querySleepSamples(wakeDayStart: Date, calendar: Calendar) async throws -> [SleepSampleInterval]
        func strengthSessions(start: Date, end: Date) async throws -> [WorkoutSession]
        func importedActivities(start: Date, end: Date) async throws -> [ImportedActivity]
        func deleteBioCoachWorkout(id: UUID, sourceBundleIdentifier: String) async throws -> Bool
        func queryHeartMetrics(start: Date, end: Date) async -> HeartMetrics?
        func queryNutritionSamples(start: Date, end: Date) async -> [NutritionSampleRecord]
        func queryBodyMass(start: Date, end: Date) async throws -> [BodyMassSample]
    }

    extension HealthKitBackendProtocol {
        func importedActivities(start _: Date, end _: Date) async throws -> [ImportedActivity] {
            []
        }

        func queryBodyMass(start _: Date, end _: Date) async throws -> [BodyMassSample] {
            []
        }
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

        func strengthSessions(start: Date, end: Date) async throws -> [WorkoutSession] {
            guard let healthStore else { return [] }
            return try await HealthKitWorkoutQuery.strengthSessions(
                start: start,
                end: end,
                store: healthStore
            )
        }

        func importedActivities(start: Date, end: Date) async throws -> [ImportedActivity] {
            guard let healthStore else { return [] }
            return try await HealthKitWorkoutQuery.importedActivities(
                start: start,
                end: end,
                store: healthStore,
                bioCoachBundleIdentifier: Bundle.main.bundleIdentifier
            )
        }

        func deleteBioCoachWorkout(id: UUID, sourceBundleIdentifier: String) async throws -> Bool {
            guard let healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.workout(HKQuery.predicateForObject(with: id))],
                sortDescriptors: []
            )
            let matches = try await descriptor.result(for: healthStore)
            guard let workout = matches.first else { return true }
            guard Set([sourceBundleIdentifier]).contains(
                workout.sourceRevision.source.bundleIdentifier
            ) else {
                return false
            }
            try await healthStore.delete([workout])
            return true
        }

        func queryHeartMetrics(start: Date, end: Date) async -> HeartMetrics? {
            guard let healthStore else { return nil }
            return await HealthKitHeartQuery.queryHeart(start: start, end: end, healthStore: healthStore)
        }

        func queryNutritionSamples(start: Date, end: Date) async -> [NutritionSampleRecord] {
            guard let healthStore else { return [] }
            return await HealthKitNutritionQuery.queryNutritionSamples(
                start: start,
                end: end,
                healthStore: healthStore
            )
        }

        func queryBodyMass(start: Date, end: Date) async throws -> [BodyMassSample] {
            guard let healthStore else { return [] }
            let type = HKQuantityType(.bodyMass)
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            let sort = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
            return try await withCheckedThrowingContinuation { continuation in
                let query = HKSampleQuery(
                    sampleType: type,
                    predicate: predicate,
                    limit: HKObjectQueryNoLimit,
                    sortDescriptors: sort
                ) { _, samples, error in
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }
                    var records: [BodyMassSample] = []
                    for sample in samples as? [HKQuantitySample] ?? [] {
                        let value = sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
                        guard value.isFinite, value.sign == .plus, value != 0 else { continue }
                        do {
                            try records.append(BodyMassSample(
                                id: sample.uuid,
                                weightKg: value,
                                recordedAt: sample.startDate,
                                source: .appleHealth
                            ))
                        } catch {
                            continue
                        }
                    }
                    continuation.resume(returning: records)
                }
                healthStore.execute(query)
            }
        }
    }
#endif
