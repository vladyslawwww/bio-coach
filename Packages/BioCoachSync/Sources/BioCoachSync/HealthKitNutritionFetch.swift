#if canImport(HealthKit)
    import Foundation
    import HealthKit

    extension HealthKitNutritionQuery {
        private struct NutrientQueryDescriptor {
            let identifier: HKQuantityTypeIdentifier
            let unit: HKUnit
            let kind: NutritionSampleRecord.NutrientKind
        }

        private static let queryDescriptors: [NutrientQueryDescriptor] = [
            NutrientQueryDescriptor(
                identifier: .dietaryEnergyConsumed,
                unit: .kilocalorie(),
                kind: .caloriesKcal
            ),
            NutrientQueryDescriptor(identifier: .dietaryProtein, unit: .gram(), kind: .proteinGrams),
            NutrientQueryDescriptor(identifier: .dietaryCarbohydrates, unit: .gram(), kind: .carbsGrams),
            NutrientQueryDescriptor(identifier: .dietaryFatTotal, unit: .gram(), kind: .fatGrams),
        ]

        static func queryNutritionSamples(
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async -> NutritionQueryOutput {
            var collected: [NutritionSampleRecord] = []
            var failures: [String] = []
            for descriptor in queryDescriptors {
                await appendSamples(
                    descriptor: descriptor,
                    range: (start, end),
                    healthStore: healthStore,
                    collected: &collected,
                    failures: &failures
                )
            }
            return NutritionQueryOutput(samples: collected, failureDescription: failures.first)
        }

        private static func appendSamples(
            descriptor: NutrientQueryDescriptor,
            range: (start: Date, end: Date),
            healthStore: HKHealthStore,
            collected: inout [NutritionSampleRecord],
            failures: inout [String]
        ) async {
            do {
                let records = try await fetchSamples(
                    descriptor: descriptor,
                    start: range.start,
                    end: range.end,
                    healthStore: healthStore
                )
                collected.append(contentsOf: records)
            } catch where HealthKitErrorClassifier.isNoData(error) {
                return
            } catch {
                failures.append(error.localizedDescription)
            }
        }

        private static func fetchSamples(
            descriptor: NutrientQueryDescriptor,
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async throws -> [NutritionSampleRecord] {
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            let samples: [HKSample] = try await withCheckedThrowingContinuation { continuation in
                let query = HKSampleQuery(
                    sampleType: HKQuantityType(descriptor.identifier),
                    predicate: predicate,
                    limit: HKObjectQueryNoLimit,
                    sortDescriptors: nil
                ) { _, results, error in
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }
                    continuation.resume(returning: results ?? [])
                }
                healthStore.execute(query)
            }
            return samples.compactMap { mapSample($0, descriptor: descriptor) }
        }

        private static func mapSample(
            _ sample: HKSample,
            descriptor: NutrientQueryDescriptor
        ) -> NutritionSampleRecord? {
            guard let quantity = sample as? HKQuantitySample else {
                return nil
            }
            return NutritionSampleRecord(
                kind: descriptor.kind,
                value: quantity.quantity.doubleValue(for: descriptor.unit),
                sourceBundleIdentifier: quantity.sourceRevision.source.bundleIdentifier,
                sourceName: quantity.sourceRevision.source.name
            )
        }
    }
#endif
