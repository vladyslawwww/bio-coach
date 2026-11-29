#if canImport(HealthKit)
    public import BioCoachDomain
    import Foundation
    import HealthKit

    /// Outcome of querying resting heart rate and HRV, preserving partial readings alongside retryable
    /// failures.
    public struct HeartQueryOutput: Equatable, Sendable {
        public let metrics: HeartMetrics?
        public let failureDescription: String?

        public init(metrics: HeartMetrics? = nil, failureDescription: String? = nil) {
            self.metrics = metrics
            self.failureDescription = failureDescription
        }
    }

    enum HealthKitHeartQuery {
        static func queryHeart(
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async -> HeartQueryOutput {
            var failures: [String] = []
            let rhr = await captureMetric(failures: &failures) {
                try await queryAverage(
                    type: HKQuantityType(.restingHeartRate),
                    unit: HKUnit.count().unitDivided(by: .minute()),
                    start: start,
                    end: end,
                    healthStore: healthStore
                )
            }
            let hrv = await captureMetric(failures: &failures) {
                try await queryAverage(
                    type: HKQuantityType(.heartRateVariabilitySDNN),
                    unit: HKUnit.secondUnit(with: .milli),
                    start: start,
                    end: end,
                    healthStore: healthStore
                )
            }
            return HeartQueryOutput(
                metrics: makeMetrics(rhr: rhr, hrv: hrv),
                failureDescription: failures.first
            )
        }

        static func makeMetrics(rhr: Double?, hrv: Double?) -> HeartMetrics? {
            guard rhr != nil || hrv != nil else { return nil }
            return HeartMetrics(restingHeartRateBpm: rhr, hrvMilliseconds: hrv)
        }

        private static func captureMetric(
            failures: inout [String],
            query: () async throws -> Double?
        ) async -> Double? {
            do {
                return try await query()
            } catch where HealthKitErrorClassifier.isNoData(error) {
                return nil
            } catch {
                failures.append(error.localizedDescription)
                return nil
            }
        }

        private static func queryAverage(
            type: HKQuantityType,
            unit: HKUnit,
            start: Date,
            end: Date,
            healthStore: HKHealthStore
        ) async throws -> Double? {
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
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
        }
    }
#endif
