#if canImport(HealthKit) && os(iOS)
    import Foundation
    import HealthKit

    public struct HealthKitCoachMedication: Encodable, Sendable {
        public let name: String
        public let nickname: String?
        public let archived: Bool
        public let scheduled: Bool
        public let form: String
    }

    @available(iOS 26.0, *)
    public extension AppleHealthKitDataSource {
        func requestCoachMedicationAuthorization() async throws {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            try await store.requestPerObjectReadAuthorization(
                for: .userAnnotatedMedicationType(),
                predicate: nil
            )
        }

        func fetchCoachMedications() async throws -> [HealthKitCoachMedication] {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            return try await Self.authorizedMedications(in: store).map {
                HealthKitCoachMedication(
                    name: $0.medication.displayText,
                    nickname: $0.nickname,
                    archived: $0.isArchived,
                    scheduled: $0.hasSchedule,
                    form: $0.medication.generalForm.rawValue
                )
            }
        }

        internal static func fetchCoachDoses(
            store: HKHealthStore,
            type: HKSampleType,
            predicate: NSPredicate,
            limit: Int
        )
            async throws -> (samples: [HealthKitCoachSample], hasMore: Bool)
        {
            let medications = try await authorizedMedications(in: store)
            guard !medications.isEmpty else { return ([], false) }
            let descriptor = HKSampleQueryDescriptor(
                predicates: [HKSamplePredicate.sample(type: type, predicate: predicate)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
                limit: limit + 1
            )
            let doses = try await descriptor.result(for: store).compactMap { $0 as? HKMedicationDoseEvent }
            let samples = doses.prefix(limit).map { dose in
                var sample = HealthKitCoachSample(sample: dose, unit: dose.unit)
                sample.unit = dose.unit.unitString
                sample.values = [
                    "dose": dose.doseQuantity,
                    "scheduled_dose": dose.scheduledDoseQuantity,
                    "log_status": Double(dose.logStatus.rawValue),
                    "schedule_type": Double(dose.scheduleType.rawValue),
                ].compactMapValues { $0 }.filter(\.value.isFinite)
                let medication = medications
                    .first { $0.medication.identifier == dose.medicationConceptIdentifier }
                sample.attributes = [
                    "medication": medication?.medication.displayText,
                    "scheduled_at": dose.scheduledDate?.ISO8601Format(),
                ].compactMapValues { $0 }
                return sample
            }
            return (samples, doses.count > limit)
        }

        private static func authorizedMedications(in store: HKHealthStore) async throws
            -> [HKUserAnnotatedMedication]
        {
            try await HKUserAnnotatedMedicationQueryDescriptor().result(for: store)
        }
    }
#endif
