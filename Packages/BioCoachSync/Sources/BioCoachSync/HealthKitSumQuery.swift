#if canImport(HealthKit)
    import Foundation
    import HealthKit

    enum HealthKitErrorClassifier {
        static func isNoData(_ error: any Error) -> Bool {
            if let hkError = error as? HKError, hkError.code == .errorNoData {
                return true
            }
            let nsError = error as NSError
            return nsError.domain == HKErrorDomain
                && nsError.code == HKError.Code.errorNoData.rawValue
        }

        static func safeNonNegativeInt(_ value: Double) -> Int {
            guard value.isFinite else {
                return 0
            }
            let capped = min(max(0, value.rounded()), Double(Int.max / 2))
            return Int(capped)
        }
    }

    enum HealthKitSumQuery {
        static func querySum(
            quantityType: HKQuantityType,
            unit: HKUnit,
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async throws -> Double? {
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            do {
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
            } catch where HealthKitErrorClassifier.isNoData(error) {
                return nil
            }
        }
    }
#endif
