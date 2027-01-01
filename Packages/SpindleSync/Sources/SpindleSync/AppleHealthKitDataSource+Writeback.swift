#if canImport(HealthKit)
    import Foundation
    import HealthKit

    extension AppleHealthKitDataSource: HealthRecordWriting {}

    public extension AppleHealthKitDataSource {
        private func writeStore() throws -> HKHealthStore {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            return store
        }

        func requestWriteAuthorization() async throws {
            let store = try writeStore()
            let types = Set(HealthWriteRecord.Kind.allCases.flatMap(\.authorizedTypes))
            try await store.requestAuthorization(toShare: types, read: [])
        }

        func writeSpindleRecord(_ record: HealthWriteRecord) async throws -> Set<String> {
            let store = try writeStore()
            if let food = record.food {
                return try await writeFood(food, record: record, store: store)
            }
            try await writeSample(record, store: store)
            return []
        }

        private func writeSample(_ record: HealthWriteRecord, store: HKHealthStore) async throws {
            let type = record.kind.sampleType
            guard store.authorizationStatus(for: type) == .sharingAuthorized else {
                throw HealthSyncError.authorizationDenied
            }
            let samples = try await ownedSamples(type: type, syncID: record.syncID, store: store)
            let signature = writeSignature(record)
            if samples.contains(where: { $0.metadata?["SpindleValue"] as? String == signature }) {
                return
            }
            let lastVersion = samples.compactMap { $0.metadata?[HKMetadataKeySyncVersion] as? Int }.max() ?? 0
            let metadata: [String: Any] = [
                HKMetadataKeySyncIdentifier: record.syncID,
                HKMetadataKeySyncVersion: lastVersion + 1,
                HKMetadataKeyWasUserEntered: true,
                "SpindleValue": signature,
            ]
            if let activity = record.kind.workoutActivity {
                guard record.end > record.start
                else { throw HealthSyncError.queryFailed("Invalid workout time.") }
                let config = HKWorkoutConfiguration()
                config.activityType = activity
                let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: nil)
                try await builder.beginCollection(at: record.start)
                try await builder.addMetadata(metadata)
                try await builder.endCollection(at: record.end)
                _ = try await builder.finishWorkout()
            } else if
                let type = type as? HKQuantityType, let unit = record.kind.quantityUnit,
                let value = record.value, value.isFinite, value > 0
            {
                try await store.save(HKQuantitySample(
                    type: type,
                    quantity: HKQuantity(unit: unit, doubleValue: value),
                    start: record.start,
                    end: record.end,
                    metadata: metadata
                ))
            } else {
                throw HealthSyncError.queryFailed("Invalid Apple Health quantity.")
            }
        }

        private func writeSignature(_ record: HealthWriteRecord) -> String {
            [
                record.kind.rawValue,
                String(record.start.timeIntervalSinceReferenceDate),
                String(record.end.timeIntervalSinceReferenceDate),
                record.value.map { String($0) } ?? "",
            ].joined(separator: ":")
        }

        func deleteSpindleRecord(_ record: HealthWriteRecord) async throws {
            let store = try writeStore()
            guard record.kind != .food else {
                guard try await deleteFood(record, store: store).isEmpty else {
                    throw HealthSyncError.authorizationDenied
                }
                return
            }
            let samples = try await ownedSamples(
                type: record.kind.sampleType,
                syncID: record.syncID,
                store: store
            )
            if !samples.isEmpty {
                try await store.delete(samples)
            }
        }

        internal func ownedSamples(
            type: HKSampleType,
            key: String = HKMetadataKeySyncIdentifier,
            syncID: String,
            store: HKHealthStore
        ) async throws -> [HKSample] {
            let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                HKQuery.predicateForObjects(from: HKSource.default()),
                HKQuery.predicateForObjects(
                    withMetadataKey: key, operatorType: .equalTo, value: syncID
                ),
            ])
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.sample(type: type, predicate: predicate)], sortDescriptors: []
            )
            return try await descriptor.result(for: store)
        }
    }

    private extension HealthWriteRecord.Kind {
        /// Apple Health asks about the nutrients in a food, not about the food.
        var authorizedTypes: [HKSampleType] {
            self == .food ? HealthFood.quantities.map(\.type) : [sampleType]
        }

        var sampleType: HKSampleType {
            switch self {
            case .food: HKCorrelationType(.food)
            case .weight: HKQuantityType(.bodyMass)
            case .bodyFat: HKQuantityType(.bodyFatPercentage)
            case .height: HKQuantityType(.height)
            case .waist: HKQuantityType(.waistCircumference)
            case .water: HKQuantityType(.dietaryWater)
            case .caffeine: HKQuantityType(.dietaryCaffeine)
            default: HKObjectType.workoutType()
            }
        }

        var quantityUnit: HKUnit? {
            switch self {
            case .weight: .gramUnit(with: .kilo)
            case .bodyFat: .percent()
            case .height, .waist: .meterUnit(with: .centi)
            case .water: .literUnit(with: .milli)
            case .caffeine: .gramUnit(with: .milli)
            default: nil
            }
        }

        var workoutActivity: HKWorkoutActivityType? {
            switch self {
            case .strength: .traditionalStrengthTraining
            case .walking: .walking
            case .running: .running
            case .cycling: .cycling
            case .swimming: .swimming
            case .rowing: .rowing
            case .flexibility: .flexibility
            case .conditioning: .other
            default: nil
            }
        }
    }
#endif
