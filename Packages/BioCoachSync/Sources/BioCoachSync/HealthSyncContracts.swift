public import BioCoachDomain
public import Foundation

/// Explicit Apple Health read-authorization state modeled across all platforms.
/// Because HealthKit keeps individual read grants private, prompt completion is modeled separately
/// from explicit write-share authorization.
public enum HealthAuthorizationStatus: String, Codable, Sendable, CaseIterable {
    case notDetermined
    case requestCompleted
    case sharingDenied
    case notAvailable

    /// Whether the app may query HealthKit for available metrics.
    public var canQueryHealthData: Bool {
        self == .requestCompleted
    }
}

/// Errors raised during Apple Health query or permission flows.
public enum HealthSyncError: Error, Equatable, Sendable {
    case healthDataUnavailable
    case authorizationDenied
    case queryFailed(String)
}

/// Deletes an exact Apple Health workout only when it was created by Bio-Coach.
public protocol HealthWorkoutDeletionSourceProtocol: Sendable {
    func deleteBioCoachWorkout(id: UUID) async throws -> Bool
}

/// Protocol boundary for Apple HealthKit / Fitatu / manual adapters so tests never hit live HealthKit.
public protocol HealthDataSourceProtocol: Sendable {
    var sourceKind: DataSourceKind { get }
    func authorizationStatus() async -> HealthAuthorizationStatus
    func requestAuthorization() async throws -> HealthAuthorizationStatus
    func fetchSnapshots(from startDate: Date, to endDate: Date) async throws -> [DailyHealthSnapshot]
    func fetchBodyMass(from startDate: Date, to endDate: Date) async throws -> [BodyMassSample]
}

public extension HealthDataSourceProtocol {
    func authorizationStatus() async -> HealthAuthorizationStatus {
        .requestCompleted
    }

    func requestAuthorization() async throws -> HealthAuthorizationStatus {
        .requestCompleted
    }

    func fetchBodyMass(from startDate: Date, to endDate: Date) async throws -> [BodyMassSample] {
        []
    }
}

/// Deterministic in-memory fake HealthKit data source for tests and explicit DEBUG launch scenarios.
public actor FakeHealthKitDataSource: HealthDataSourceProtocol {
    public let sourceKind: DataSourceKind
    private var currentStatus: HealthAuthorizationStatus
    private var stagedSnapshots: [DailyHealthSnapshot]
    private var stagedBodyMass: [BodyMassSample]
    private var simulatedError: HealthSyncError?
    private let clearErrorAfterFailure: Bool

    public init(
        sourceKind: DataSourceKind = .appleHealth,
        initialStatus: HealthAuthorizationStatus = .notDetermined,
        snapshots: [DailyHealthSnapshot] = [],
        bodyMass: [BodyMassSample] = [],
        simulatedError: HealthSyncError? = nil,
        clearErrorAfterFailure: Bool = false
    ) {
        self.sourceKind = sourceKind
        currentStatus = initialStatus
        stagedSnapshots = snapshots
        stagedBodyMass = bodyMass
        self.simulatedError = simulatedError
        self.clearErrorAfterFailure = clearErrorAfterFailure
    }

    public func setStatus(_ status: HealthAuthorizationStatus) {
        currentStatus = status
    }

    public func setSnapshots(_ snapshots: [DailyHealthSnapshot]) {
        stagedSnapshots = snapshots
    }

    public func setBodyMass(_ samples: [BodyMassSample]) {
        stagedBodyMass = samples
    }

    public func setSimulatedError(_ error: HealthSyncError?) {
        simulatedError = error
    }

    public func authorizationStatus() async -> HealthAuthorizationStatus {
        currentStatus
    }

    public func requestAuthorization() async throws -> HealthAuthorizationStatus {
        if let error = consumeErrorIfNeeded() {
            throw error
        }
        if currentStatus == .notDetermined {
            currentStatus = .requestCompleted
        }
        return currentStatus
    }

    public func fetchSnapshots(from startDate: Date, to endDate: Date) async throws -> [DailyHealthSnapshot] {
        if let error = consumeErrorIfNeeded() {
            throw error
        }
        guard currentStatus.canQueryHealthData else {
            return []
        }
        return stagedSnapshots.filter { $0.day >= startDate && $0.day <= endDate }
    }

    public func fetchBodyMass(from startDate: Date, to endDate: Date) async throws -> [BodyMassSample] {
        if let error = consumeErrorIfNeeded() {
            throw error
        }
        guard currentStatus.canQueryHealthData else { return [] }
        return stagedBodyMass.filter { $0.recordedAt >= startDate && $0.recordedAt <= endDate }
    }

    private func consumeErrorIfNeeded() -> HealthSyncError? {
        guard let error = simulatedError else {
            return nil
        }
        if clearErrorAfterFailure {
            simulatedError = nil
        }
        return error
    }
}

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
