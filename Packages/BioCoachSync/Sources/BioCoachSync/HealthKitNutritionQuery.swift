import BioCoachDomain
import Foundation

/// Platform-agnostic dietary sample used to aggregate and attribute nutrition totals strictly by source.
public struct NutritionSampleRecord: Equatable, Sendable {
    public enum NutrientKind: String, CaseIterable, Sendable {
        case caloriesKcal
        case proteinGrams
        case carbsGrams
        case fatGrams
    }

    public let kind: NutrientKind
    public let value: Double
    public let sourceBundleIdentifier: String
    public let sourceName: String

    public init(
        kind: NutrientKind,
        value: Double,
        sourceBundleIdentifier: String,
        sourceName: String
    ) {
        self.kind = kind
        self.value = value
        self.sourceBundleIdentifier = sourceBundleIdentifier
        self.sourceName = sourceName
    }

    public var isFitatu: Bool {
        sourceBundleIdentifier.localizedCaseInsensitiveContains("fitatu")
            || sourceName.localizedCaseInsensitiveContains("fitatu")
    }
}

/// Outcome of querying dietary samples, preserving partial samples alongside retryable failures.
public struct NutritionQueryOutput: Equatable, Sendable {
    public let samples: [NutritionSampleRecord]
    public let failureDescription: String?

    public init(samples: [NutritionSampleRecord] = [], failureDescription: String? = nil) {
        self.samples = samples
        self.failureDescription = failureDescription
    }
}

enum HealthKitNutritionQuery {
    private static let defaultTargetCalories = 2400
    private static let defaultTargetProtein = 160.0

    /// Aggregates samples strictly within their provenance group (Fitatu vs Apple Health/other)
    /// while preserving missing nutrients as nil and genuine zero readings as 0.
    static func aggregateBySource(from samples: [NutritionSampleRecord]) -> [DailyNutrition] {
        guard !samples.isEmpty else {
            return []
        }
        let fitatu = summarize(samples: samples.filter(\.isFitatu), source: .fitatuViaHealthKit)
        let other = summarize(samples: samples.filter { !$0.isFitatu }, source: .appleHealth)
        return [fitatu, other].compactMap(\.self)
    }

    /// Selects the highest-fidelity nutrition summary per nutrient, preferring Fitatu while retaining
    /// available non-Fitatu nutrients with explicit per-nutrient provenance and missing values as nil.
    static func selectPreferredNutrition(from samples: [NutritionSampleRecord]) -> DailyNutrition? {
        HealthSnapshotMerger.mergeNutrition(aggregateBySource(from: samples))
    }

    private static func summarize(
        samples: [NutritionSampleRecord],
        source: DataSourceKind
    ) -> DailyNutrition? {
        let calories = sumNutrient(.caloriesKcal, in: samples).map(safeNonNegativeInt)
        let protein = sumNutrient(.proteinGrams, in: samples)
        let carbs = sumNutrient(.carbsGrams, in: samples)
        let fat = sumNutrient(.fatGrams, in: samples)
        guard calories != nil || protein != nil || carbs != nil || fat != nil else {
            return nil
        }
        return DailyNutrition(
            measuredCaloriesKcal: calories,
            measuredProteinGrams: protein,
            measuredCarbsGrams: carbs,
            measuredFatGrams: fat,
            targetCaloriesKcal: defaultTargetCalories,
            targetProteinGrams: defaultTargetProtein,
            source: source
        )
    }

    private static func sumNutrient(
        _ kind: NutritionSampleRecord.NutrientKind,
        in samples: [NutritionSampleRecord]
    ) -> Double? {
        let matching = samples.filter { $0.kind == kind && $0.value.isFinite }
        guard !matching.isEmpty else {
            return nil
        }
        return matching.reduce(0.0) { $0 + max(0.0, $1.value) }
    }

    private static func safeNonNegativeInt(_ value: Double) -> Int {
        guard value.isFinite, value > 0 else {
            return 0
        }
        return Int(min(value.rounded(), Double(Int.max / 2)))
    }
}
