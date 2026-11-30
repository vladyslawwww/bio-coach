import BioCoachDomain
import Foundation

#if canImport(HealthKit)
    import HealthKit
#endif

/// Platform-agnostic dietary sample used to aggregate and attribute nutrition totals strictly by source.
struct NutritionSampleRecord: Equatable, Sendable {
    enum NutrientKind: String, CaseIterable, Sendable {
        case caloriesKcal
        case proteinGrams
        case carbsGrams
        case fatGrams
    }

    let kind: NutrientKind
    let value: Double
    let sourceBundleIdentifier: String
    let sourceName: String

    var isFitatu: Bool {
        sourceBundleIdentifier.localizedCaseInsensitiveContains("fitatu")
            || sourceName.localizedCaseInsensitiveContains("fitatu")
    }
}

enum HealthKitNutritionQuery {
    private static let defaultTargetCalories = 2400
    private static let defaultTargetProtein = 160.0

    /// Aggregates samples strictly within their provenance group (Fitatu vs Apple Health/other)
    /// so mixed-source totals are never misattributed as Fitatu and Fitatu macros are preserved
    /// even when dietary calories are missing.
    static func aggregateBySource(from samples: [NutritionSampleRecord]) -> [DailyNutrition] {
        guard !samples.isEmpty else {
            return []
        }
        let fitatuSamples = samples.filter(\.isFitatu)
        let otherSamples = samples.filter { !$0.isFitatu }

        var results: [DailyNutrition] = []
        if let fitatu = summarize(samples: fitatuSamples, source: .fitatuViaHealthKit) {
            results.append(fitatu)
        }
        if let other = summarize(samples: otherSamples, source: .appleHealth) {
            results.append(other)
        }
        return results
    }

    /// Selects the highest-fidelity single nutrition summary from aggregated source records.
    static func selectPreferredNutrition(from samples: [NutritionSampleRecord]) -> DailyNutrition? {
        let grouped = aggregateBySource(from: samples)
        return grouped.first { $0.source == .fitatuViaHealthKit } ?? grouped.first
    }

    private static func summarize(
        samples: [NutritionSampleRecord],
        source: DataSourceKind
    ) -> DailyNutrition? {
        guard !samples.isEmpty else {
            return nil
        }
        var calories = 0.0
        var protein = 0.0
        var carbs = 0.0
        var fat = 0.0

        for sample in samples {
            let clamped = max(0.0, sample.value)
            switch sample.kind {
            case .caloriesKcal:
                calories += clamped
            case .proteinGrams:
                protein += clamped
            case .carbsGrams:
                carbs += clamped
            case .fatGrams:
                fat += clamped
            }
        }

        return DailyNutrition(
            caloriesKcal: Int(calories.rounded()),
            proteinGrams: protein,
            carbsGrams: carbs,
            fatGrams: fat,
            targetCaloriesKcal: defaultTargetCalories,
            targetProteinGrams: defaultTargetProtein,
            source: source,
            reportedFields: Set(samples.map { field(for: $0.kind) })
        )
    }

    private static func field(for kind: NutritionSampleRecord.NutrientKind) -> NutritionField {
        switch kind {
        case .caloriesKcal: .calories
        case .proteinGrams: .protein
        case .carbsGrams: .carbohydrates
        case .fatGrams: .fat
        }
    }

    #if canImport(HealthKit)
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
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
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
    #endif
}
