#if canImport(HealthKit)
    import BioCoachDomain
    import Foundation
    import HealthKit

    extension AppleHealthKitDataSource {
        private struct DayMetrics {
            let steps: Double?
            let energy: Double?
            let sleep: SleepRecord?
            let heart: HeartMetrics?
            let nutrition: DailyNutrition?
        }

        func queryDay(
            dayId: String,
            dayStart: Date,
            dayEnd: Date
        ) async -> (snapshot: DailyHealthSnapshot?, failures: [String]) {
            var failures: [String] = []
            let steps: Double? = await captureResult(fallback: nil, failures: &failures) {
                try await backend.queryStepCount(start: dayStart, end: dayEnd)
            }
            let energy: Double? = await captureResult(fallback: nil, failures: &failures) {
                try await backend.queryActiveEnergy(start: dayStart, end: dayEnd)
            }
            let sleepSamples = await captureResult(fallback: [], failures: &failures) {
                try await backend.querySleepSamples(wakeDayStart: dayStart, calendar: calendar)
            }
            let heartOutput = await captureResult(fallback: HeartQueryOutput(), failures: &failures) {
                try await backend.queryHeartMetrics(start: dayStart, end: dayEnd)
            }
            let nutritionOutput = await captureResult(fallback: NutritionQueryOutput(), failures: &failures) {
                try await backend.queryNutritionSamples(start: dayStart, end: dayEnd)
            }
            failures.append(contentsOf: [
                heartOutput.failureDescription,
                nutritionOutput.failureDescription,
            ].compactMap(\.self))

            let metrics = DayMetrics(
                steps: steps,
                energy: energy,
                sleep: HealthKitSleepQuery.computeSleepRecord(
                    from: sleepSamples,
                    wakeDayStart: dayStart,
                    calendar: calendar
                ),
                heart: heartOutput.metrics,
                nutrition: HealthKitNutritionQuery.selectPreferredNutrition(from: nutritionOutput.samples)
            )
            return (makeSnapshot(dayId: dayId, dayStart: dayStart, metrics: metrics), failures)
        }

        private func makeSnapshot(
            dayId: String,
            dayStart: Date,
            metrics: DayMetrics
        ) -> DailyHealthSnapshot? {
            let hasAnyMetric = metrics.steps != nil || metrics.energy != nil || metrics.sleep != nil
                || metrics.heart != nil || metrics.nutrition != nil
            guard hasAnyMetric else {
                return nil
            }
            return DailyHealthSnapshot(
                id: dayId,
                day: dayStart,
                steps: metrics.steps.map(HealthKitErrorClassifier.safeNonNegativeInt) ?? 0,
                activeEnergyKcal: metrics.energy.map(HealthKitErrorClassifier.safeNonNegativeInt) ?? 0,
                sleep: metrics.sleep,
                nutrition: metrics.nutrition,
                mood: nil,
                workouts: [],
                heart: metrics.heart,
                hasMeasuredSteps: metrics.steps != nil,
                hasMeasuredActiveEnergy: metrics.energy != nil
            )
        }

        private func captureResult<T>(
            fallback: T,
            failures: inout [String],
            query: () async throws -> T
        ) async -> T {
            do {
                return try await query()
            } catch where HealthKitErrorClassifier.isNoData(error) {
                return fallback
            } catch {
                failures.append(error.localizedDescription)
                return fallback
            }
        }
    }
#endif
