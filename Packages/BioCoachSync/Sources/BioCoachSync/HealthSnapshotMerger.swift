public import BioCoachDomain
public import Foundation

/// Deterministic deduplicator preventing double-counted workouts/calories across HealthKit and Fitatu.
public struct HealthSnapshotMerger: Sendable {
    public init() {}

    /// Merges multiple source snapshots for the same calendar day (`id`), preferring higher-fidelity sources.
    public func merge(
        _ snapshots: [DailyHealthSnapshot],
        excludingWorkoutIDs: Set<UUID> = [],
        excludingAppleHealthWorkouts: Bool = false
    ) -> [DailyHealthSnapshot] {
        let grouped = Dictionary(grouping: snapshots, by: \.id)
        return grouped.keys.sorted().compactMap { dayId in
            guard let candidates = grouped[dayId], let primary = candidates.first else {
                return nil
            }
            let measuredSteps = candidates.compactMap(\.measuredSteps)
            let measuredEnergy = candidates.compactMap(\.measuredActiveEnergyKcal)
            let sleep = candidates.compactMap(\.sleep).last
            let nutrition = preferredNutrition(from: candidates.compactMap(\.nutrition))
            let mood = candidates.compactMap(\.mood).last
            let workouts = deduplicateWorkouts(candidates.flatMap(\.workouts))
                .filter {
                    !excludingWorkoutIDs.contains($0.id)
                        && !(excludingAppleHealthWorkouts && $0.source == .appleHealth)
                }
            let importedActivities = Dictionary(
                candidates.flatMap(\.importedActivities).map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            ).values.sorted { $0.id.uuidString < $1.id.uuidString }
            let heart = preferredHeart(from: candidates)

            return DailyHealthSnapshot(
                id: dayId,
                day: primary.day,
                steps: measuredSteps.max() ?? 0,
                activeEnergyKcal: measuredEnergy.max() ?? 0,
                sleep: sleep,
                nutrition: nutrition,
                mood: mood,
                workouts: workouts,
                importedActivities: importedActivities,
                heart: heart,
                hasMeasuredSteps: !measuredSteps.isEmpty,
                hasMeasuredActiveEnergy: !measuredEnergy.isEmpty
            )
        }
    }

    private func preferredNutrition(from records: [DailyNutrition]) -> DailyNutrition? {
        records.first { $0.source == .fitatuViaHealthKit }
            ?? records.first { $0.source == .fitatuImport }
            ?? records.first { $0.source == .manualEntry }
            ?? records.first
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
        let unique = workouts.filter { seenIds.insert($0.id).inserted }
        let logged = unique.filter { !$0.sets.isEmpty && $0.source != .appleHealth }
        return unique.filter { workout in
            guard workout.source == .appleHealth, workout.sets.isEmpty else { return true }
            return !logged.contains {
                abs($0.startedAt.timeIntervalSince(workout.startedAt)) <= 120
                    && abs(Double($0.durationMinutes) - Double(workout.durationMinutes)) <= 5
            }
        }
    }
}
