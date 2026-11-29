public import BioCoachDomain
public import Foundation

/// Explicit Apple Health authorization status modeled across all platforms.
public enum HealthAuthorizationStatus: String, Codable, Sendable, CaseIterable {
    case notDetermined
    case sharingAuthorized
    case sharingDenied
    case notAvailable
}

/// Errors raised during Apple Health query or permission flows.
public enum HealthSyncError: Error, Equatable, Sendable {
    case healthDataUnavailable
    case authorizationDenied
    case queryFailed(String)
}

/// Protocol boundary for Apple HealthKit / Fitatu / manual adapters so tests never hit live HealthKit.
public protocol HealthSyncDataSourceProtocol: Sendable {
    var sourceKind: DataSourceKind { get }
    func authorizationStatus() async -> HealthAuthorizationStatus
    func requestAuthorization() async throws -> HealthAuthorizationStatus
    func fetchSnapshots(from startDate: Date, to endDate: Date) async throws -> [DailyHealthSnapshot]
}

public extension HealthSyncDataSourceProtocol {
    func authorizationStatus() async -> HealthAuthorizationStatus {
        .sharingAuthorized
    }

    func requestAuthorization() async throws -> HealthAuthorizationStatus {
        .sharingAuthorized
    }
}

/// Canonical data source contract extending HealthSyncDataSourceProtocol.
public protocol HealthDataSourceProtocol: HealthSyncDataSourceProtocol {}

/// Deterministic in-memory or fake HealthKit data source for tests and previews.
public actor FakeHealthKitDataSource: HealthDataSourceProtocol {
    public let sourceKind: DataSourceKind
    private var currentStatus: HealthAuthorizationStatus
    private var stagedSnapshots: [DailyHealthSnapshot]
    private var simulatedError: HealthSyncError?
    public private(set) var requestAuthorizationCallCount: Int = 0

    public init(
        sourceKind: DataSourceKind = .appleHealth,
        initialStatus: HealthAuthorizationStatus = .notDetermined,
        snapshots: [DailyHealthSnapshot] = [],
        simulatedError: HealthSyncError? = nil
    ) {
        self.sourceKind = sourceKind
        currentStatus = initialStatus
        stagedSnapshots = snapshots
        self.simulatedError = simulatedError
    }

    public func setStatus(_ status: HealthAuthorizationStatus) {
        currentStatus = status
    }

    public func setSnapshots(_ snapshots: [DailyHealthSnapshot]) {
        stagedSnapshots = snapshots
    }

    public func setSimulatedError(_ error: HealthSyncError?) {
        simulatedError = error
    }

    public func authorizationStatus() async -> HealthAuthorizationStatus {
        currentStatus
    }

    public func requestAuthorization() async throws -> HealthAuthorizationStatus {
        requestAuthorizationCallCount += 1
        if let error = simulatedError {
            throw error
        }
        if currentStatus == .notDetermined {
            currentStatus = .sharingAuthorized
        }
        return currentStatus
    }

    public func fetchSnapshots(from startDate: Date, to endDate: Date) async throws -> [DailyHealthSnapshot] {
        if let error = simulatedError {
            throw error
        }
        guard currentStatus == .sharingAuthorized else {
            return []
        }
        return stagedSnapshots.filter { $0.day >= startDate && $0.day <= endDate }
    }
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
            let heart = preferredHeart(from: candidates)

            return DailyHealthSnapshot(
                id: dayId,
                day: primary.day,
                steps: maxSteps,
                activeEnergyKcal: maxEnergy,
                sleep: sleep,
                nutrition: nutrition,
                mood: mood,
                workouts: workouts,
                heart: heart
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
