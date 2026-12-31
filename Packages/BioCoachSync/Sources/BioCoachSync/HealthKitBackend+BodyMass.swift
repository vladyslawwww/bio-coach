#if canImport(HealthKit)
    import BioCoachDomain
    import Foundation
    import HealthKit

    extension LiveHealthKitBackend {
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
                        if
                            sample.sourceRevision.source == .default(),
                            (sample.metadata?[HKMetadataKeySyncIdentifier] as? String)?
                                .hasPrefix("weight:") == true
                        {
                            continue
                        }
                        let value = sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
                        guard value.isFinite, value > 0 else { continue }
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
