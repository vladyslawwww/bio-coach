#if canImport(HealthKit) && os(iOS)
    public import Foundation
    import HealthKit

    public extension AppleHealthKitDataSource {
        /// Identifiers are discoverable without reading or disclosing any personal records.
        static var coachSampleIdentifiers: [String] {
            let samples = HealthKitCoachCatalog.samples + HealthKitCoachCatalog
                .objectSamples + HealthKitCoachCatalog.clinicalRecords
            let special = [coachActivitySummaryIdentifier] + [coachMedicationIdentifier].compactMap(\.self)
            return (samples.map(\.identifier) + coachCharacteristicIdentifiers + special).sorted()
        }

        static var coachMedicationIdentifier: String? {
            if #available(iOS 26.0, *) {
                return HKObjectType.userAnnotatedMedicationType().identifier
            }
            return nil
        }

        static var coachCharacteristicIdentifiers: [String] {
            HealthKitCoachCatalog.characteristics.map(\.identifier)
        }

        func requestCoachHealthAuthorization() async throws {
            let samples = Set<HKObjectType>(HealthKitCoachCatalog.samples)
            try await backend
                .requestAuthorization(readTypes: samples.union(HealthKitCoachCatalog.characteristics))
        }

        func fetchCoachCharacteristic(type identifier: String) throws -> [String: Int] {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            switch HKCharacteristicTypeIdentifier(rawValue: identifier) {
            case .activityMoveMode: return try ["mode": store.activityMoveMode().activityMoveMode.rawValue]
            case .biologicalSex: return try ["sex": store.biologicalSex().biologicalSex.rawValue]
            case .bloodType: return try ["blood_type": store.bloodType().bloodType.rawValue]
            case .dateOfBirth:
                let date = try store.dateOfBirthComponents()
                return ["year": date.year, "month": date.month, "day": date.day].compactMapValues { $0 }
            case .fitzpatrickSkinType: return try ["skin_type": store.fitzpatrickSkinType().skinType.rawValue]
            case .wheelchairUse: return try ["wheelchair_use": store.wheelchairUse().wheelchairUse.rawValue]
            default: throw HealthSyncError.queryFailed("Unknown Apple Health characteristic.")
            }
        }

        func fetchCoachSamples(
            type identifier: String,
            from start: Date,
            to end: Date,
            limit: Int
        ) async throws -> (samples: [HealthKitCoachSample], hasMore: Bool) {
            let types = HealthKitCoachCatalog.samples + HealthKitCoachCatalog
                .objectSamples + HealthKitCoachCatalog.clinicalRecords
            guard
                let type = types.first(where: { $0.identifier == identifier }),
                start < end,
                (1 ... 100).contains(limit)
            else { throw HealthSyncError.queryFailed("Invalid Apple Health sample request.") }
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            if let prescription = type as? HKPrescriptionType {
                try await store.requestPerObjectReadAuthorization(for: prescription, predicate: predicate)
            }
            if #available(iOS 26.0, *), type is HKMedicationDoseEventType {
                return try await Self.fetchCoachDoses(
                    store: store,
                    type: type,
                    predicate: predicate,
                    limit: limit
                )
            }
            return try await fetchStandardCoachSamples(
                store: store,
                type: type,
                predicate: predicate,
                limit: limit
            )
        }

        private func fetchStandardCoachSamples(
            store: HKHealthStore,
            type: HKSampleType,
            predicate: NSPredicate,
            limit: Int
        ) async throws -> (samples: [HealthKitCoachSample], hasMore: Bool) {
            let descriptor = HKSampleQueryDescriptor(
                predicates: [HKSamplePredicate.sample(type: type, predicate: predicate)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
                limit: HealthKitCoachPagination.queryLimit(for: limit)
            )
            let samples = try await descriptor.result(for: store)
            guard !samples.isEmpty else { return ([], false) }
            let unit = try await preferredUnit(for: type, in: store)
            return (
                samples.prefix(limit).map { HealthKitCoachSample(sample: $0, unit: unit) },
                HealthKitCoachPagination.hasMore(sampleCount: samples.count, limit: limit)
            )
        }

        private func preferredUnit(for type: HKSampleType, in store: HKHealthStore) async throws -> HKUnit? {
            guard let quantityType = type as? HKQuantityType else { return nil }
            guard let unit = try await store.preferredUnits(for: [quantityType])[quantityType] else {
                throw HealthSyncError.queryFailed("Apple Health did not provide a unit for this type.")
            }
            return unit
        }
    }
#endif

enum HealthKitCoachPagination {
    static func queryLimit(for limit: Int) -> Int {
        limit + 1
    }

    static func hasMore(sampleCount: Int, limit: Int) -> Bool {
        sampleCount > limit
    }
}
