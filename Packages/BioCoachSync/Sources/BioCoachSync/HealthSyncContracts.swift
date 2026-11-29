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
    case partialSyncFailed(snapshots: [DailyHealthSnapshot], message: String)
}

/// Protocol boundary for Apple HealthKit / Fitatu / manual adapters so tests never hit live HealthKit.
public protocol HealthDataSourceProtocol: Sendable {
    var sourceKind: DataSourceKind { get }
    func authorizationStatus() async -> HealthAuthorizationStatus
    func requestAuthorization() async throws -> HealthAuthorizationStatus
    func fetchSnapshots(from startDate: Date, to endDate: Date) async throws -> [DailyHealthSnapshot]
}

public extension HealthDataSourceProtocol {
    func authorizationStatus() async -> HealthAuthorizationStatus {
        .requestCompleted
    }

    func requestAuthorization() async throws -> HealthAuthorizationStatus {
        .requestCompleted
    }
}

/// Deterministic in-memory fake HealthKit data source for tests and explicit DEBUG launch scenarios.
public actor FakeHealthKitDataSource: HealthDataSourceProtocol {
    public let sourceKind: DataSourceKind
    private var currentStatus: HealthAuthorizationStatus
    private var stagedSnapshots: [DailyHealthSnapshot]
    private var simulatedError: HealthSyncError?
    private let clearErrorAfterFailure: Bool

    public init(
        sourceKind: DataSourceKind = .appleHealth,
        initialStatus: HealthAuthorizationStatus = .notDetermined,
        snapshots: [DailyHealthSnapshot] = [],
        simulatedError: HealthSyncError? = nil,
        clearErrorAfterFailure: Bool = false
    ) {
        self.sourceKind = sourceKind
        currentStatus = initialStatus
        stagedSnapshots = snapshots
        self.simulatedError = simulatedError
        self.clearErrorAfterFailure = clearErrorAfterFailure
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
