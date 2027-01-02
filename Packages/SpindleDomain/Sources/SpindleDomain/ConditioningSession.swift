public import Foundation

/// A manually recorded cardio, mobility, or rehabilitation session.
public struct ConditioningSession: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let activity: String
    public let startedAt: Date
    public let durationSeconds: Int
    public let distanceMeters: Double?
    public let averageHeartRateBPM: Int?
    public let maxHeartRateBPM: Int?
    public let heartRateZoneSeconds: [Int]?
    public let averagePowerWatts: Double?
    public let perceivedExertion: Int?
    public let notes: String?

    public init(
        id: UUID = UUID(),
        activity: String,
        startedAt: Date,
        durationSeconds: Int,
        distanceMeters: Double? = nil,
        averageHeartRateBPM: Int? = nil,
        maxHeartRateBPM: Int? = nil,
        heartRateZoneSeconds: [Int]? = nil,
        averagePowerWatts: Double? = nil,
        perceivedExertion: Int? = nil,
        notes: String? = nil
    ) throws {
        let activity = activity.trimmingCharacters(in: .whitespacesAndNewlines)
        let zones = heartRateZoneSeconds ?? []
        guard
            !activity.isEmpty, activity.count <= 80,
            (1 ... 86400).contains(durationSeconds),
            [distanceMeters, averagePowerWatts].compactMap(\.self).allSatisfy({ $0.isFinite && $0 >= 0 }),
            [averageHeartRateBPM, maxHeartRateBPM].compactMap(\.self).allSatisfy({ $0 > 0 }),
            (averageHeartRateBPM ?? 0) <= (maxHeartRateBPM ?? Int.max),
            zones.count <= 5, zones.allSatisfy({ (0 ... durationSeconds).contains($0) }),
            zones.reduce(0, +) <= durationSeconds,
            perceivedExertion.map({ (0 ... 10).contains($0) }) ?? true
        else { throw DomainValidationError.invalidConditioningSession }
        self.id = id
        self.activity = activity
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.averageHeartRateBPM = averageHeartRateBPM
        self.maxHeartRateBPM = maxHeartRateBPM
        self.heartRateZoneSeconds = heartRateZoneSeconds
        self.averagePowerWatts = averagePowerWatts
        self.perceivedExertion = perceivedExertion
        self.notes = notes
    }

    /// Mobility and rehab are worth logging, but they do not raise the heart rate like cardio does.
    public var isCardio: Bool {
        let name = activity.lowercased()
        return !["mobility", "stretch", "flexibility", "rehab", "physio", "foam roll"]
            .contains { name.contains($0) }
    }

    /// Makes a day no rest day. A walk does not, as with the walks of Apple Health.
    public var isTraining: Bool {
        let name = activity.lowercased()
        return isCardio && !["walk", "spacer", "ходьб", "прогулян"].contains { name.contains($0) }
    }

    public var paceSecondsPerKilometer: Double? {
        guard let distanceMeters, distanceMeters > 0 else { return nil }
        let pace = Double(durationSeconds) * 1000 / distanceMeters
        return pace.isFinite ? pace : nil
    }
}
