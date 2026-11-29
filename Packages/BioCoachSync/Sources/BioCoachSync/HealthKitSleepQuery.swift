#if canImport(HealthKit)
    import BioCoachDomain
    import Foundation
    import HealthKit

    enum HealthKitSleepQuery {
        static func querySleep(start: Date, end: Date, healthStore: HKHealthStore) async -> SleepRecord? {
            let sleepType = HKCategoryType(.sleepAnalysis)
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            let samples: [HKSample]
            do {
                samples = try await withCheckedThrowingContinuation { continuation in
                    let query = HKSampleQuery(
                        sampleType: sleepType,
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
            } catch {
                return nil
            }

            return computeSleepRecord(from: samples)
        }

        static func computeBedtimeHour(hour: Double, minute: Double) -> Double {
            hour + (minute / 60.0)
        }

        static func computeSleepRecord(from samples: [HKSample]) -> SleepRecord? {
            guard !samples.isEmpty else { return nil }
            var totalAsleepSeconds: TimeInterval = 0
            var earliestStart: Date?

            for sample in samples {
                if
                    let cat = sample as? HKCategorySample,
                    cat.value != HKCategoryValueSleepAnalysis.awake.rawValue
                {
                    totalAsleepSeconds += cat.endDate.timeIntervalSince(cat.startDate)
                    if let currentEarliest = earliestStart {
                        if cat.startDate < currentEarliest {
                            earliestStart = cat.startDate
                        }
                    } else {
                        earliestStart = cat.startDate
                    }
                }
            }

            let hours = totalAsleepSeconds / 3600.0
            let bedtimeHour: Double
            if let earliestStart {
                let cal = Calendar.current
                let hour = Double(cal.component(.hour, from: earliestStart))
                let minute = Double(cal.component(.minute, from: earliestStart))
                bedtimeHour = computeBedtimeHour(hour: hour, minute: minute)
            } else {
                bedtimeHour = 23.0
            }
            return SleepRecord(durationHours: hours, bedtimeHour24: bedtimeHour)
        }
    }
#endif
