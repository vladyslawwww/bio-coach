import BioCoachDomain
import Foundation

/// Range-safe, locale-aware formatter for nutrition metrics, provenance badges, and manual summaries.
enum NutritionDisplayFormatter {
    static func badgeText(for nutrition: DailyNutrition?) -> String? {
        guard let nutrition, nutrition.hasFitatuNutrients else {
            return nil
        }
        guard nutrition.isMixedSource else {
            return "Fitatu via HealthKit"
        }
        if nutrition.nutrientSources.contains(.manualEntry) {
            return "Fitatu + Manual"
        }
        return "Fitatu + Health"
    }

    static func metricsSummary(for nutrition: DailyNutrition?, locale: Locale = .current) -> String {
        guard let nutrition else {
            return "—"
        }
        let showSources = nutrition.isMixedSource
        let kcal = formatCalories(
            nutrition.measuredCaloriesKcal,
            source: showSources ? nutrition.caloriesSource : nil
        )
        let protein = formatMacro(
            nutrition.measuredProteinGrams,
            label: "P",
            source: showSources ? nutrition.proteinSource : nil,
            locale: locale
        )
        let carbs = formatMacro(
            nutrition.measuredCarbsGrams,
            label: "C",
            source: showSources ? nutrition.carbsSource : nil,
            locale: locale
        )
        let fat = formatMacro(
            nutrition.measuredFatGrams,
            label: "F",
            source: showSources ? nutrition.fatSource : nil,
            locale: locale
        )
        return "\(kcal) • \(protein) • \(carbs) • \(fat)"
    }

    static func manualSummary(for nutrition: DailyNutrition, locale: Locale = .current) -> String {
        let kcal = nutrition.measuredCaloriesKcal.map { "\($0) kcal" } ?? "— kcal"
        let protein = nutrition.measuredProteinGrams
            .map { "\(formatDecimal($0, locale: locale))g P" } ?? "— P"
        let carbs = nutrition.measuredCarbsGrams
            .map { "\(formatDecimal($0, locale: locale))g C" } ?? "— C"
        let fat = nutrition.measuredFatGrams
            .map { "\(formatDecimal($0, locale: locale))g F" } ?? "— F"
        return "Manual: \(kcal) • \(protein) • \(carbs) • \(fat)"
    }

    static func formatDecimal(_ value: Double, locale: Locale = .current) -> String {
        guard value.isFinite else {
            return ""
        }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 6
        return formatter.string(from: NSNumber(value: value)) ?? ""
    }

    static func formatRoundedInteger(_ value: Double, locale: Locale = .current) -> String {
        guard value.isFinite else {
            return "—"
        }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value.rounded())) ?? "—"
    }

    private static func formatCalories(_ value: Int?, source: DataSourceKind?) -> String {
        guard let value else {
            return "— kcal"
        }
        return appendSource("\(value) kcal", source: source)
    }

    private static func formatMacro(
        _ value: Double?,
        label: String,
        source: DataSourceKind?,
        locale: Locale
    ) -> String {
        guard let value, value.isFinite else {
            return "— \(label)"
        }
        return appendSource("\(formatRoundedInteger(value, locale: locale))g \(label)", source: source)
    }

    private static func appendSource(_ base: String, source: DataSourceKind?) -> String {
        guard let source else {
            return base
        }
        return "\(base) (\(shortSourceLabel(source)))"
    }

    private static func shortSourceLabel(_ source: DataSourceKind) -> String {
        switch source {
        case .fitatuViaHealthKit, .fitatuImport: "Fitatu"
        case .appleHealth, .appleWatch: "Health"
        case .manualEntry: "Manual"
        }
    }
}
