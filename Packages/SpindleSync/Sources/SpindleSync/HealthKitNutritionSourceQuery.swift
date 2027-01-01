#if canImport(HealthKit)
    import Foundation
    import HealthKit

    extension HealthKitNutritionQuery {
        private struct NutrientQueryDescriptor {
            let identifier: HKQuantityTypeIdentifier
            let unit: HKUnit
            let kind: NutritionSampleRecord.NutrientKind
        }

        static func queryNutritionSamples(
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async -> [NutritionSampleRecord] {
            let descriptors: [NutrientQueryDescriptor] = [
                NutrientQueryDescriptor(
                    identifier: .dietaryEnergyConsumed,
                    unit: .kilocalorie(),
                    kind: .caloriesKcal
                ),
                NutrientQueryDescriptor(identifier: .dietaryProtein, unit: .gram(), kind: .proteinGrams),
                NutrientQueryDescriptor(identifier: .dietaryCarbohydrates, unit: .gram(), kind: .carbsGrams),
                NutrientQueryDescriptor(identifier: .dietaryFatTotal, unit: .gram(), kind: .fatGrams),
            ]
            var collected: [NutritionSampleRecord] = []
            for descriptor in descriptors {
                let records = await fetchSamples(
                    descriptor: descriptor,
                    start: start,
                    end: end,
                    healthStore: healthStore
                )
                collected.append(contentsOf: records)
            }
            return collected
        }

        private static func fetchSamples(
            descriptor: NutrientQueryDescriptor,
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async -> [NutritionSampleRecord] {
            // Spindle's own food comes from its log. Reading its copy back would count it twice.
            let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate),
                NSCompoundPredicate(
                    notPredicateWithSubpredicate: HKQuery.predicateForObjects(from: HKSource.default())
                ),
            ])
            do {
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
                return samples.compactMap { sample in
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
            } catch {
                return []
            }
        }
    }
#endif
