public import Foundation

public struct SleepStageTotals: Codable, Equatable, Sendable {
    public let coreMinutes: Double
    public let deepMinutes: Double
    public let remMinutes: Double
    public let awakeMinutes: Double

    public init(coreMinutes: Double, deepMinutes: Double, remMinutes: Double, awakeMinutes: Double) {
        self.coreMinutes = coreMinutes
        self.deepMinutes = deepMinutes
        self.remMinutes = remMinutes
        self.awakeMinutes = awakeMinutes
    }
}

/// Nightly sleep record with local bedtime hour (24h scale, e.g., 23.5 = 23:30, 24.5 = 00:30).
public struct SleepRecord: Codable, Equatable, Sendable {
    public let durationHours: Double
    /// Bedtime expressed in continuous evening hours (e.g., 22.5 = 22:30, 24.5 = 00:30 next day).
    public let bedtimeHour24: Double
    public let restingHeartRateBpm: Double?
    public let hrvMilliseconds: Double?
    public let attributedToWakeDay: Bool?
    public let onsetAt: Date?
    public let lastAsleepAt: Date?
    public let stageTotals: SleepStageTotals?
    public let sourceBundle: String?

    public init(
        durationHours: Double,
        bedtimeHour24: Double,
        restingHeartRateBpm: Double? = nil,
        hrvMilliseconds: Double? = nil,
        attributedToWakeDay: Bool? = nil,
        onsetAt: Date? = nil,
        lastAsleepAt: Date? = nil,
        stageTotals: SleepStageTotals? = nil,
        sourceBundle: String? = nil
    ) {
        self.durationHours = max(0, durationHours)
        self.bedtimeHour24 = bedtimeHour24
        self.restingHeartRateBpm = restingHeartRateBpm
        self.hrvMilliseconds = hrvMilliseconds
        self.attributedToWakeDay = attributedToWakeDay
        self.onsetAt = onsetAt
        self.lastAsleepAt = lastAsleepAt
        self.stageTotals = stageTotals
        self.sourceBundle = sourceBundle
    }
}

/// Daily resting heart rate and heart rate variability metrics from Apple HealthKit or connected monitors.
public struct HeartMetrics: Codable, Equatable, Sendable {
    public let restingHeartRateBpm: Double?
    public let hrvMilliseconds: Double?

    public init(
        restingHeartRateBpm: Double? = nil,
        hrvMilliseconds: Double? = nil
    ) {
        self.restingHeartRateBpm = restingHeartRateBpm.map { max(0, $0) }
        self.hrvMilliseconds = hrvMilliseconds.map { max(0, $0) }
    }
}

/// Daily subjective mood and ADHD friction check-in (1...5 scale) with optional context tags.
public struct MoodCheckIn: Codable, Equatable, Sendable {
    public let moodScore: Int
    public let energyScore: Int
    public let stressScore: Int
    public let tags: [String]

    private enum CodingKeys: String, CodingKey {
        case moodScore, energyScore, stressScore, tags
    }

    public init(moodScore: Int, energyScore: Int, stressScore: Int, tags: [String] = []) {
        self.moodScore = min(max(moodScore, 1), 5)
        self.energyScore = min(max(energyScore, 1), 5)
        self.stressScore = min(max(stressScore, 1), 5)
        var seen: Set<String> = []
        self.tags = tags.compactMap { raw in
            let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { return nil }
            let key = cleaned.lowercased()
            guard seen.insert(key).inserted else { return nil }
            return cleaned
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let mood = try container.decode(Int.self, forKey: .moodScore)
        let energy = try container.decode(Int.self, forKey: .energyScore)
        let stress = try container.decode(Int.self, forKey: .stressScore)
        let tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        self.init(moodScore: mood, energyScore: energy, stressScore: stress, tags: tags)
    }
}
