/// Nightly sleep record with local bedtime hour (24h scale, e.g., 23.5 = 23:30, 24.5 = 00:30).
public struct SleepRecord: Codable, Equatable, Sendable {
    public let durationHours: Double
    /// Bedtime expressed in continuous evening hours (e.g., 22.5 = 22:30, 24.5 = 00:30 next day).
    public let bedtimeHour24: Double
    public let restingHeartRateBpm: Double?
    public let hrvMilliseconds: Double?

    public init(
        durationHours: Double,
        bedtimeHour24: Double,
        restingHeartRateBpm: Double? = nil,
        hrvMilliseconds: Double? = nil
    ) {
        self.durationHours = max(0, durationHours)
        self.bedtimeHour24 = bedtimeHour24
        self.restingHeartRateBpm = restingHeartRateBpm
        self.hrvMilliseconds = hrvMilliseconds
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

/// Daily subjective mood and ADHD friction check-in (1...5 scale).
public struct MoodCheckIn: Codable, Equatable, Sendable {
    public let moodScore: Int
    public let energyScore: Int
    public let stressScore: Int

    public init(moodScore: Int, energyScore: Int, stressScore: Int) {
        self.moodScore = min(max(moodScore, 1), 5)
        self.energyScore = min(max(energyScore, 1), 5)
        self.stressScore = min(max(stressScore, 1), 5)
    }
}
