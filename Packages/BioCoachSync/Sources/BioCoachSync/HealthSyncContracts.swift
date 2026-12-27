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
