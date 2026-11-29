public import BioCoachDomain
import Foundation

/// Deterministic deduplicator preventing double-counted workouts/calories across HealthKit and Fitatu.
public struct HealthSnapshotMerger: Sendable {
    public init() {}

    /// Merges multiple source snapshots for the same calendar day (`id`), preferring higher-fidelity sources.
    public func merge(_ snapshots: [DailyHealthSnapshot]) -> [DailyHealthSnapshot] {
        let grouped = Dictionary(grouping: snapshots, by: \.id)
        return grouped.keys.sorted().compactMap { dayId in
            guard let candidates = grouped[dayId], let primary = candidates.first else {
                return nil
            }
            let measuredSteps = candidates.compactMap(\.measuredSteps)
            let measuredEnergy = candidates.compactMap(\.measuredActiveEnergyKcal)
            return DailyHealthSnapshot(
                id: dayId,
                day: primary.day,
                steps: measuredSteps.max() ?? 0,
                activeEnergyKcal: measuredEnergy.max() ?? 0,
                sleep: candidates.compactMap(\.sleep).first,
                nutrition: Self.mergeNutrition(candidates.compactMap(\.nutrition)),
                mood: candidates.compactMap(\.mood).last,
                workouts: deduplicateWorkouts(candidates.flatMap(\.workouts)),
                heart: preferredHeart(from: candidates),
                hasMeasuredSteps: !measuredSteps.isEmpty,
                hasMeasuredActiveEnergy: !measuredEnergy.isEmpty
            )
        }
    }

    public static func mergeNutrition(_ records: [DailyNutrition]) -> DailyNutrition? {
        guard let primary = records.first else {
            return nil
        }
        let calories = bestMeasured(in: records) { rec in
            rec.measuredCaloriesKcal.map { ($0, rec.caloriesSource ?? rec.source) }
        }
        let protein = bestMeasured(in: records) { rec in
            rec.measuredProteinGrams.map { ($0, rec.proteinSource ?? rec.source) }
        }
        let carbs = bestMeasured(in: records) { rec in
            rec.measuredCarbsGrams.map { ($0, rec.carbsSource ?? rec.source) }
        }
        let fat = bestMeasured(in: records) { rec in
            rec.measuredFatGrams.map { ($0, rec.fatSource ?? rec.source) }
        }
        guard calories != nil || protein != nil || carbs != nil || fat != nil else {
            return nil
        }
        let sources = Set([calories?.1, protein?.1, carbs?.1, fat?.1].compactMap(\.self))
        let topSource = sources.count == 1 ? (sources.first ?? primary.source) : .appleHealth
        return DailyNutrition(
            measuredCaloriesKcal: calories?.0,
            measuredProteinGrams: protein?.0,
            measuredCarbsGrams: carbs?.0,
            measuredFatGrams: fat?.0,
            targetCaloriesKcal: primary.targetCaloriesKcal,
            targetProteinGrams: primary.targetProteinGrams,
            source: topSource,
            caloriesSource: calories?.1,
            proteinSource: protein?.1,
            carbsSource: carbs?.1,
            fatSource: fat?.1
        )
    }

    private static func bestMeasured<T>(
        in records: [DailyNutrition],
        extract: (DailyNutrition) -> (T, DataSourceKind)?
    ) -> (T, DataSourceKind)? {
        records.compactMap(extract).max { sourcePriority($0.1) < sourcePriority($1.1) }
    }

    private static func sourcePriority(_ source: DataSourceKind) -> Int {
        switch source {
        case .fitatuViaHealthKit: 4
        case .fitatuImport: 3
        case .manualEntry: 2
        case .appleHealth: 1
        case .appleWatch: 0
        }
    }

    private func preferredHeart(from candidates: [DailyHealthSnapshot]) -> HeartMetrics? {
        let rhr = candidates.compactMap { $0.heart?.restingHeartRateBpm ?? $0.sleep?.restingHeartRateBpm }
            .first
        let hrv = candidates.compactMap { $0.heart?.hrvMilliseconds ?? $0.sleep?.hrvMilliseconds }.first
        guard rhr != nil || hrv != nil else {
            return nil
        }
        return HeartMetrics(restingHeartRateBpm: rhr, hrvMilliseconds: hrv)
    }

    private func deduplicateWorkouts(_ workouts: [WorkoutSession]) -> [WorkoutSession] {
        var seenIds: Set<UUID> = []
        return workouts.filter { seenIds.insert($0.id).inserted }
    }
}
