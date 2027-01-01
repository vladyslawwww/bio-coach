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
    public let isPartialDay: Bool?

    private enum CodingKeys: String, CodingKey {
        case caloriesKcal, proteinGrams, carbsGrams, fatGrams
        case targetCaloriesKcal, targetProteinGrams, source, reportedFields, isPartialDay
    }

    public init(
        caloriesKcal: Int,
        proteinGrams: Double,
        carbsGrams: Double,
        fatGrams: Double,
        targetCaloriesKcal: Int,
        targetProteinGrams: Double,
        source: DataSourceKind = .fitatuViaHealthKit,
        reportedFields: Set<NutritionField> = Set(NutritionField.allCases),
        isPartialDay: Bool? = nil
    ) {
        self.caloriesKcal = max(0, caloriesKcal)
        self.proteinGrams = max(0, proteinGrams)
        self.carbsGrams = max(0, carbsGrams)
        self.fatGrams = max(0, fatGrams)
        self.targetCaloriesKcal = max(1, targetCaloriesKcal)
        self.targetProteinGrams = max(1, targetProteinGrams)
        self.source = source
        self.reportedFields = reportedFields
        self.isPartialDay = isPartialDay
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
        isPartialDay = try values.decodeIfPresent(Bool.self, forKey: .isPartialDay)
        reportedFields = try values.decode(Set<NutritionField>.self, forKey: .reportedFields)
    }

    /// What a day's food entries add up to. `nil` without entries, since nothing logged is not zero eaten.
    public init?(foodLog entries: [FoodEntry], target: NutritionDailyTarget) {
        guard !entries.isEmpty else { return nil }
        let totals = FoodTotals(entries)
        self.init(
            caloriesKcal: Int(totals.energyKcal.rounded()),
            proteinGrams: totals.proteinGrams,
            carbsGrams: totals.carbsGrams,
            fatGrams: totals.fatGrams,
            targetCaloriesKcal: target.caloriesKcal,
            targetProteinGrams: target.proteinGrams,
            source: entries.allSatisfy { $0.source == .fitatuImport } ? .fitatuImport : .manualEntry
        )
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
            weeklyCaloriesKcal > 0, weeklyProteinGrams.isFinite, weeklyProteinGrams > 0,
            minimumDailyTarget.caloriesKcal > 0,
            minimumDailyTarget.proteinGrams.isFinite, minimumDailyTarget.proteinGrams > 0,
            maximumDailyTarget.caloriesKcal >= minimumDailyTarget.caloriesKcal,
            maximumDailyTarget.proteinGrams >= minimumDailyTarget.proteinGrams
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
    public static let standard = Self(caloriesKcal: 2400, proteinGrams: 160)

    public let caloriesKcal: Int
    public let proteinGrams: Double

    public let carbsGrams: Double?
    public let fatGrams: Double?

    public init(caloriesKcal: Int, proteinGrams: Double, carbsGrams: Double? = nil, fatGrams: Double? = nil) {
        self.caloriesKcal = caloriesKcal
        self.proteinGrams = proteinGrams
        self.carbsGrams = carbsGrams
        self.fatGrams = fatGrams
    }
}
