import BioCoachDomain
import Foundation

#if canImport(HealthKit)
    import HealthKit
#endif

/// Platform-agnostic sleep stage classification mirroring HealthKit sleep analysis categories.
enum SleepStageKind: Hashable, Sendable {
    case inBed
    case awake
    case asleepUnspecified
    case asleepCore
    case asleepDeep
    case asleepREM

    var isEligibleAsleep: Bool {
        switch self {
        case .asleepUnspecified, .asleepCore, .asleepDeep, .asleepREM:
            true
        case .inBed, .awake:
            false
        }
    }
}

/// Platform-agnostic sleep interval used for deterministic overnight attribution and overlap merging.
struct SleepSampleInterval: Equatable, Sendable {
    let startDate: Date
    let endDate: Date
    let stage: SleepStageKind
    var sourceBundle: String?
}

enum HealthKitSleepQuery {
    /// Wake-day attribution window: prior evening 18:00 through wake-day 18:00.
    /// Forms a disjoint 24-hour partition so overnight sessions crossing midnight stay whole on wake day.
    static func attributionWindow(for wakeDayStart: Date, calendar: Calendar) -> (start: Date, end: Date) {
        let start = calendar.date(byAdding: .hour, value: -6, to: wakeDayStart)
            ?? wakeDayStart.addingTimeInterval(-6 * 3600)
        let end = calendar.date(byAdding: .hour, value: 18, to: wakeDayStart)
            ?? wakeDayStart.addingTimeInterval(18 * 3600)
        return (start, end)
    }

    static func computeBedtimeHour(
        earliestStart: Date,
        wakeDayStart: Date,
        calendar: Calendar
    ) -> Double {
        let hour = Double(calendar.component(.hour, from: earliestStart))
        let minute = Double(calendar.component(.minute, from: earliestStart))
        let base = hour + (minute / 60.0)
        return earliestStart < wakeDayStart ? base : 24.0 + base
    }

    static func computeSleepRecord(
        from samples: [SleepSampleInterval],
        wakeDayStart: Date,
        calendar: Calendar
    ) -> SleepRecord? {
        let window = attributionWindow(for: wakeDayStart, calendar: calendar)
        let clipped = samples.compactMap { sample -> (start: Date, end: Date)? in
            guard sample.stage.isEligibleAsleep else {
                return nil
            }
            let clampedStart = max(sample.startDate, window.start)
            let clampedEnd = min(sample.endDate, window.end)
            guard clampedEnd > clampedStart else {
                return nil
            }
            return (clampedStart, clampedEnd)
        }
        guard !clipped.isEmpty else {
            return nil
        }

        let merged = mergeOverlappingIntervals(clipped)
        let totalSeconds = merged.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
        guard let earliest = merged.first?.start else {
            return nil
        }

        let bedtime = computeBedtimeHour(
            earliestStart: earliest,
            wakeDayStart: wakeDayStart,
            calendar: calendar
        )
        return SleepRecord(
            durationHours: totalSeconds / 3600.0,
            bedtimeHour24: bedtime,
            attributedToWakeDay: true,
            onsetAt: earliest,
            lastAsleepAt: merged.last?.end,
            stageTotals: stageTotals(samples, within: window),
            sourceBundle: preferredStageSource(samples).first?.sourceBundle
        )
    }

    static func mergeOverlappingIntervals(
        _ intervals: [(start: Date, end: Date)]
    ) -> [(start: Date, end: Date)] {
        let sorted = intervals.sorted { $0.start < $1.start }
        var merged: [(start: Date, end: Date)] = []
        for interval in sorted {
            if let last = merged.last, interval.start <= last.end {
                merged[merged.count - 1].end = max(last.end, interval.end)
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    #if canImport(HealthKit)
        static func querySleepSamples(
            wakeDayStart: Date,
            calendar: Calendar,
            healthStore: HKHealthStore
        ) async throws -> [SleepSampleInterval] {
            let sleepType = HKCategoryType(.sleepAnalysis)
            let window = attributionWindow(for: wakeDayStart, calendar: calendar)
            let predicate = HKQuery.predicateForSamples(withStart: window.start, end: window.end, options: [])
            let samples: [HKSample] = try await withCheckedThrowingContinuation { continuation in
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
            return samples.compactMap(mapCategorySample)
        }

        private static func mapCategorySample(_ sample: HKSample) -> SleepSampleInterval? {
            guard
                let category = sample as? HKCategorySample,
                let value = HKCategoryValueSleepAnalysis(rawValue: category.value)
            else {
                return nil
            }
            let stage: SleepStageKind = switch value {
            case .inBed:
                .inBed
            case .awake:
                .awake
            case .asleepUnspecified:
                .asleepUnspecified
            case .asleepCore:
                .asleepCore
            case .asleepDeep:
                .asleepDeep
            case .asleepREM:
                .asleepREM
            @unknown default:
                .inBed
            }
            return SleepSampleInterval(
                startDate: category.startDate,
                endDate: category.endDate,
                stage: stage,
                sourceBundle: category.sourceRevision.source.bundleIdentifier
            )
        }
    #endif
}
