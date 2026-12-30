#if canImport(HealthKit) && os(iOS)
    public import Foundation
    import HealthKit

    extension HealthKitCoachCatalog {
        static let clinicalRecords: [HKClinicalType] = [
            .allergyRecord, .clinicalNoteRecord, .conditionRecord, .coverageRecord, .immunizationRecord,
            .labResultRecord, .medicationRecord, .procedureRecord, .vitalSignRecord,
        ].compactMap { HKObjectType.clinicalType(forIdentifier: $0) }
    }

    public extension AppleHealthKitDataSource {
        func requestClinicalHealthAuthorization() async throws {
            try await backend.requestAuthorization(readTypes: Set(HealthKitCoachCatalog.clinicalRecords))
        }

        func fetchCoachClinicalRecord(
            type identifier: String,
            id: UUID,
            offset: Int
        ) async throws -> (text: String, nextOffset: Int?) {
            guard
                let type = HealthKitCoachCatalog.clinicalRecords
                    .first(where: { $0.identifier == identifier }),
                let store = (backend as? LiveHealthKitBackend)?.healthStore,
                offset >= 0
            else { throw HealthSyncError.queryFailed("Invalid clinical record request.") }
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.clinicalRecord(type: type, predicate: HKQuery.predicateForObject(with: id))],
                sortDescriptors: [],
                limit: 1
            )
            guard
                let resource = try await descriptor.result(for: store).first?.fhirResource,
                let text = String(data: resource.data, encoding: .utf8)
            else { throw HealthSyncError.queryFailed("No readable clinical record with that identifier.")
            }
            let remainder = text.dropFirst(offset)
            let page = remainder.prefix(6000)
            return (String(page), page.endIndex < text.endIndex ? offset + page.count : nil)
        }
    }
#endif
