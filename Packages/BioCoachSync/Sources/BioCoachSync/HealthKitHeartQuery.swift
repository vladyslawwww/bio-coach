#if canImport(HealthKit)
    import BioCoachDomain
    import Foundation
    import HealthKit

    enum HealthKitHeartQuery {
        static func queryHeart(start: Date, end: Date, healthStore: HKHealthStore) async -> HeartMetrics? {
            let rhr = await queryAverage(
                type: HKQuantityType(.restingHeartRate),
                unit: HKUnit.count().unitDivided(by: .minute()),
                start: start,
                end: end,
                healthStore: healthStore
            )
            let hrv = await queryAverage(
                type: HKQuantityType(.heartRateVariabilitySDNN),
                unit: HKUnit.secondUnit(with: .milli),
                start: start,
                end: end,
                healthStore: healthStore
            )
            return makeMetrics(rhr: rhr, hrv: hrv)
        }

        static func makeMetrics(rhr: Double?, hrv: Double?) -> HeartMetrics? {
            guard rhr != nil || hrv != nil else { return nil }
            return HeartMetrics(restingHeartRateBpm: rhr, hrvMilliseconds: hrv)
        }

        private static func queryAverage(
            type: HKQuantityType,
            unit: HKUnit,
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async -> Double? {
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            do {
                return try await withCheckedThrowingContinuation { continuation in
                    let query = HKStatisticsQuery(
                        quantityType: type,
                        quantitySamplePredicate: predicate,
                        options: .discreteAverage
                    ) { _, stats, error in
                        if let error {
                            continuation.resume(throwing: error)
                            return
                        }
                        continuation.resume(returning: stats?.averageQuantity()?.doubleValue(for: unit))
                    }
                    healthStore.execute(query)
                }
            } catch {
                return nil
            }
        }
    }
#endif
