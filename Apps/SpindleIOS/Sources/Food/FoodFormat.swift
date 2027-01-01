import Foundation
import SpindleDomain
import SwiftUI

extension DynamicTypeSize {
    /// Name and button side by side, or stacked when the text is too large for that.
    var foodRow: AnyLayout {
        isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: SpindleSpacing.xs))
            : AnyLayout(HStackLayout(spacing: SpindleSpacing.sm))
    }
}

extension Double {
    /// "63", "1.5". Never more digits than a kitchen scale shows.
    var foodAmount: String {
        formatted(.number.precision(.fractionLength(0 ... 1)))
    }

    var kcal: String {
        "\(formatted(.number.precision(.fractionLength(0)))) kcal"
    }

    /// For a text field that `foodNumber` reads back.
    var foodInput: String {
        formatted(.number.grouping(.never).precision(.fractionLength(0 ... 2)))
    }
}

extension String {
    /// A typed number with a comma or a point.
    var foodNumber: Double? {
        let value = Double(trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        return value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }
}

extension FoodUnit {
    func describe(_ amount: Double) -> String {
        switch self {
        case .grams: "\(amount.foodAmount) g"
        case .milliliters: "\(amount.foodAmount) ml"
        case .servings: amount == 1 ? "1 serving" : "\(amount.foodAmount) servings"
        }
    }

    var symbol: String {
        switch self {
        case .grams: "g"
        case .milliliters: "ml"
        case .servings: "servings"
        }
    }
}

extension FoodFacts {
    var macros: String {
        "Protein \(proteinGrams.foodAmount) g, carbs \(carbsGrams.foodAmount) g, fat \(fatGrams.foodAmount) g"
    }
}

extension FoodOrigin {
    var label: String {
        switch self {
        case .label: "From the pack"
        case .openFoodFacts: "Open Food Facts"
        case .fitatuImport: "From Fitatu"
        case .manual: "Typed in"
        case .cooked: "Your dish"
        case .referenceTable: "Ciqual food table"
        case .estimate: "Clew's estimate"
        }
    }
}

extension Nutrient {
    var label: String {
        switch self {
        case .sugars: "Sugars"
        case .saturates: "Saturated fat"
        case .monounsaturates: "Monounsaturated fat"
        case .polyunsaturates: "Polyunsaturated fat"
        case .omega3: "Omega-3"
        case .omega6: "Omega-6"
        case .fiber: "Fibre"
        case .salt: "Salt"
        case .cholesterol: "Cholesterol"
        case .caffeine: "Caffeine"
        case .vitaminA: "Vitamin A"
        case .vitaminB1: "Vitamin B1"
        case .vitaminB2: "Vitamin B2"
        case .vitaminB3: "Vitamin B3"
        case .vitaminB5: "Vitamin B5"
        case .vitaminB6: "Vitamin B6"
        case .biotin: "Biotin"
        case .folate: "Folate"
        case .vitaminB12: "Vitamin B12"
        case .vitaminC: "Vitamin C"
        case .vitaminD: "Vitamin D"
        case .vitaminE: "Vitamin E"
        case .vitaminK: "Vitamin K"
        case .calcium: "Calcium"
        case .copper: "Copper"
        case .iodine: "Iodine"
        case .iron: "Iron"
        case .magnesium: "Magnesium"
        case .phosphorus: "Phosphorus"
        case .potassium: "Potassium"
        case .selenium: "Selenium"
        case .zinc: "Zinc"
        }
    }

    func describe(_ amount: Double) -> String {
        let digits = amount < 10 ? 0 ... 2 : 0 ... 0
        return "\(amount.formatted(.number.precision(.fractionLength(digits)))) \(unit.rawValue)"
    }
}
