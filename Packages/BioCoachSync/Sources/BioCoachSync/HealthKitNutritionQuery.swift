#if canImport(HealthKit)
    import BioCoachDomain
    import Foundation
    import HealthKit

    enum HealthKitNutritionQuery {
        static func queryNutrition(
            start: Date,
            end: Date,
            healthStore: HKHealthStore,
            querySum: (HKQuantityType, HKUnit, Date, Date) async -> Double
        ) async -> DailyNutrition? {
            let calories = await querySum(HKQuantityType(.dietaryEnergyConsumed), .kilocalorie(), start, end)
            let protein = await querySum(HKQuantityType(.dietaryProtein), .gram(), start, end)
            let carbs = await querySum(HKQuantityType(.dietaryCarbohydrates), .gram(), start, end)
            let fat = await querySum(HKQuantityType(.dietaryFatTotal), .gram(), start, end)

            guard calories > 0 || protein > 0 || carbs > 0 || fat > 0 else {
                return nil
            }

            let isFitatu = await detectFitatuSource(
                for: HKQuantityType(.dietaryEnergyConsumed),
                start: start,
                end: end,
                healthStore: healthStore
            )
            return DailyNutrition(
                caloriesKcal: Int(calories),
                proteinGrams: protein,
                carbsGrams: carbs,
                fatGrams: fat,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: isFitatu ? .fitatuViaHealthKit : .appleHealth
            )
        }

        private static func detectFitatuSource(
            for type: HKQuantityType,
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async -> Bool {
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            do {
                return try await withCheckedThrowingContinuation { continuation in
                    let query = HKSampleQuery(
                        sampleType: type,
                        predicate: predicate,
                        limit: 10,
                        sortDescriptors: nil
                    ) { _, samples, error in
                        if let error {
                            continuation.resume(throwing: error)
                            return
                        }
                        let found = (samples ?? []).contains { sample in
                            sample.sourceRevision.source.bundleIdentifier
                                .localizedCaseInsensitiveContains("fitatu")
                        }
                        continuation.resume(returning: found)
                    }
                    healthStore.execute(query)
                }
            } catch {
                return false
            }
        }
    }
#endif
