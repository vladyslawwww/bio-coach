public import Foundation

/// Daily nutrition totals typically synchronized from Fitatu via Apple HealthKit.
public struct DailyNutrition: Codable, Equatable, Sendable {
    public let caloriesKcal: Int
    public let proteinGrams: Double
    public let carbsGrams: Double
    public let fatGrams: Double
    public let targetCaloriesKcal: Int
    public let targetProteinGrams: Double
    public let source: DataSourceKind
    public let reportedFields: Set<NutritionField>

    private enum CodingKeys: String, CodingKey {
        case caloriesKcal, proteinGrams, carbsGrams, fatGrams
        case targetCaloriesKcal, targetProteinGrams, source, reportedFields
    }

    public init(
        caloriesKcal: Int,
        proteinGrams: Double,
        carbsGrams: Double,
        fatGrams: Double,
        targetCaloriesKcal: Int,
        targetProteinGrams: Double,
        source: DataSourceKind = .fitatuViaHealthKit,
        reportedFields: Set<NutritionField> = Set(NutritionField.allCases)
    ) {
        self.caloriesKcal = max(0, caloriesKcal)
        self.proteinGrams = max(0, proteinGrams)
        self.carbsGrams = max(0, carbsGrams)
        self.fatGrams = max(0, fatGrams)
        self.targetCaloriesKcal = max(1, targetCaloriesKcal)
        self.targetProteinGrams = max(1, targetProteinGrams)
        self.source = source
        self.reportedFields = reportedFields
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        caloriesKcal = try max(0, values.decode(Int.self, forKey: .caloriesKcal))
        proteinGrams = try max(0, values.decode(Double.self, forKey: .proteinGrams))
        carbsGrams = try max(0, values.decode(Double.self, forKey: .carbsGrams))
        fatGrams = try max(0, values.decode(Double.self, forKey: .fatGrams))
        targetCaloriesKcal = try max(1, values.decode(Int.self, forKey: .targetCaloriesKcal))
        targetProteinGrams = try max(1, values.decode(Double.self, forKey: .targetProteinGrams))
        source = try values.decode(DataSourceKind.self, forKey: .source)
        reportedFields = try values.decodeIfPresent(Set<NutritionField>.self, forKey: .reportedFields)
            ?? Set(NutritionField.allCases)
    }

    public var isComplete: Bool {
        reportedFields.count == NutritionField.allCases.count
    }
}

public enum NutritionField: String, Codable, CaseIterable, Sendable {
    case calories
    case protein
    case carbohydrates
    case fat
}

/// A target entered and approved by the user for one calendar week.
public struct NutritionTargetAgreement: Codable, Equatable, Sendable {
    public let weekStart: Date
    public let weeklyCaloriesKcal: Int
    public let weeklyProteinGrams: Double
    public let minimumDailyTarget: NutritionDailyTarget
    public let maximumDailyTarget: NutritionDailyTarget

    private enum CodingKeys: String, CodingKey {
        case weekStart, weeklyCaloriesKcal, weeklyProteinGrams, minimumDailyTarget, maximumDailyTarget
    }

    public init(
        weekStart: Date,
        weeklyCaloriesKcal: Int,
        weeklyProteinGrams: Double,
        minimumDailyTarget: NutritionDailyTarget,
        maximumDailyTarget: NutritionDailyTarget
    ) throws {
        guard
            weeklyCaloriesKcal.signum() == 1,
            weeklyProteinGrams.isFinite,
            weeklyProteinGrams.sign == .plus,
            minimumDailyTarget.caloriesKcal.signum() == 1,
            minimumDailyTarget.proteinGrams.isFinite,
            minimumDailyTarget.proteinGrams.sign == .plus,
            min(minimumDailyTarget.caloriesKcal, maximumDailyTarget.caloriesKcal)
            == minimumDailyTarget.caloriesKcal,
            min(minimumDailyTarget.proteinGrams, maximumDailyTarget.proteinGrams)
            == minimumDailyTarget.proteinGrams
        else {
            throw DomainValidationError.invalidNutritionTargetAgreement
        }
        self.weekStart = weekStart
        self.weeklyCaloriesKcal = weeklyCaloriesKcal
        self.weeklyProteinGrams = weeklyProteinGrams
        self.minimumDailyTarget = minimumDailyTarget
        self.maximumDailyTarget = maximumDailyTarget
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            weekStart: values.decode(Date.self, forKey: .weekStart),
            weeklyCaloriesKcal: values.decode(Int.self, forKey: .weeklyCaloriesKcal),
            weeklyProteinGrams: values.decode(Double.self, forKey: .weeklyProteinGrams),
            minimumDailyTarget: values.decode(NutritionDailyTarget.self, forKey: .minimumDailyTarget),
            maximumDailyTarget: values.decode(NutritionDailyTarget.self, forKey: .maximumDailyTarget)
        )
    }
}

public struct NutritionDailyTarget: Codable, Equatable, Sendable {
    public let caloriesKcal: Int
    public let proteinGrams: Double

    public init(caloriesKcal: Int, proteinGrams: Double) {
        self.caloriesKcal = caloriesKcal
        self.proteinGrams = proteinGrams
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

    public init(
        durationHours: Double,
        bedtimeHour24: Double,
        restingHeartRateBpm: Double? = nil,
        hrvMilliseconds: Double? = nil,
        attributedToWakeDay: Bool? = nil
    ) {
        self.durationHours = max(0, durationHours)
        self.bedtimeHour24 = bedtimeHour24
        self.restingHeartRateBpm = restingHeartRateBpm
        self.hrvMilliseconds = hrvMilliseconds
        self.attributedToWakeDay = attributedToWakeDay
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
