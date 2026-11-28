public import BioCoachDomain
public import Foundation

/// Protocol boundary for Apple HealthKit / Fitatu / manual adapters so tests never hit live HealthKit.
public protocol HealthDataSourceProtocol: Sendable {
    var sourceKind: DataSourceKind { get }
    func fetchSnapshots(from startDate: Date, to endDate: Date) async throws -> [DailyHealthSnapshot]
}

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
            let maxSteps = candidates.map(\.steps).max() ?? primary.steps
            let maxEnergy = candidates.map(\.activeEnergyKcal).max() ?? primary.activeEnergyKcal
            let sleep = candidates.compactMap(\.sleep).first
            let nutrition = preferredNutrition(from: candidates.compactMap(\.nutrition))
            let mood = candidates.compactMap(\.mood).last
            let workouts = deduplicateWorkouts(candidates.flatMap(\.workouts))

            return DailyHealthSnapshot(
                id: dayId,
                day: primary.day,
                steps: maxSteps,
                activeEnergyKcal: maxEnergy,
                sleep: sleep,
                nutrition: nutrition,
                mood: mood,
                workouts: workouts
            )
        }
    }

    private func preferredNutrition(from records: [DailyNutrition]) -> DailyNutrition? {
        records.first { $0.source == .fitatuViaHealthKit }
            ?? records.first { $0.source == .fitatuImport }
            ?? records.first
    }

    private func deduplicateWorkouts(_ workouts: [WorkoutSession]) -> [WorkoutSession] {
        var seenIds: Set<UUID> = []
        return workouts.filter { seenIds.insert($0.id).inserted }
    }
}
