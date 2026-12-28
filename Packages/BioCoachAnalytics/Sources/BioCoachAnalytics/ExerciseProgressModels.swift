public import BioCoachDomain
public import Foundation

/// Personal record milestone broken by a logged working set.
public enum ExercisePRKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case maxWeight
    case estimatedOneRepMax
    case maxSetVolume

    public var shortLabel: String {
        switch self {
        case .maxWeight: "Weight PR"
        case .estimatedOneRepMax: "1RM PR"
        case .maxSetVolume: "Volume PR"
        }
    }
}

/// Aggregated performance for one exercise inside one historical workout session.
public struct ExerciseSessionRecord: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let date: Date
    public let sets: [ExerciseSetLog]
    public let bestWeightKg: Double
    public let bestEstimated1RMKg: Double
    public let totalVolumeKg: Double
    public let totalReps: Int

    public init(sessionID: UUID, date: Date, sets: [ExerciseSetLog]) {
        id = sessionID
        self.date = date
        self.sets = sets
        let working = sets.filter { !$0.isWarmup }
        let basis = working.isEmpty ? sets : working
        bestWeightKg = basis.map(\.loadKg).max() ?? 0
        bestEstimated1RMKg = basis.map(\.estimatedOneRepMaxKg).max() ?? 0
        totalVolumeKg = basis.reduce(0) { $0 + $1.setVolumeKg }
        totalReps = basis.reduce(0) { $0 + $1.reps }
    }
}

/// All-time personal records for a single exercise across logged workout history.
public struct ExerciseAllTimePRs: Equatable, Sendable {
    public let maxWeightKg: Double?
    public let maxWeightReps: Int?
    public let bestEstimated1RMKg: Double?
    public let maxSetVolumeKg: Double?
    public let maxReps: Int?
    public let totalWorkingSets: Int
    public let sessionCount: Int

    public init(
        maxWeightKg: Double? = nil,
        maxWeightReps: Int? = nil,
        bestEstimated1RMKg: Double? = nil,
        maxSetVolumeKg: Double? = nil,
        maxReps: Int? = nil,
        totalWorkingSets: Int = 0,
        sessionCount: Int = 0
    ) {
        self.maxWeightKg = maxWeightKg
        self.maxWeightReps = maxWeightReps
        self.bestEstimated1RMKg = bestEstimated1RMKg
        self.maxSetVolumeKg = maxSetVolumeKg
        self.maxReps = maxReps
        self.totalWorkingSets = totalWorkingSets
        self.sessionCount = sessionCount
    }
}
