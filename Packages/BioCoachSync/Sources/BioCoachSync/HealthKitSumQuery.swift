#if canImport(HealthKit)
    import Foundation
    import HealthKit

    enum HealthKitSumQuery {
        static func querySum(
            quantityType: HKQuantityType,
            unit: HKUnit,
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async throws -> Double? {
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            return try await withCheckedThrowingContinuation { continuation in
                let query = HKStatisticsQuery(
                    quantityType: quantityType,
                    quantitySamplePredicate: predicate,
                    options: .cumulativeSum
                ) { _, stats, error in
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }
                    continuation.resume(returning: stats?.sumQuantity()?.doubleValue(for: unit))
                }
                healthStore.execute(query)
            }
        }
    }
#endif
