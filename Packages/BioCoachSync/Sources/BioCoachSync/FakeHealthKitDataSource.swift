public import BioCoachDomain
public import Foundation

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
