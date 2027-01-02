/// Nutrients beyond energy, protein, carbohydrates and fat. Each has one fixed unit.
public enum Nutrient: String, CaseIterable, Codable, CodingKeyRepresentable, Equatable, Sendable {
    case sugars, saturates, monounsaturates, polyunsaturates, omega3, omega6, fiber, salt
    case cholesterol, caffeine
    case vitaminA, vitaminB1, vitaminB2, vitaminB3, vitaminB5, vitaminB6, biotin, folate, vitaminB12
    case vitaminC, vitaminD, vitaminE, vitaminK
    case calcium, copper, iodine, iron, magnesium, phosphorus, potassium, selenium, zinc

    public enum Unit: String, Codable, Equatable, Sendable {
        case grams = "g"
        case milligrams = "mg"
        case micrograms = "µg"

        public var perGram: Double {
            switch self {
            case .grams: 1
            case .milligrams: 1000
            case .micrograms: 1_000_000
            }
        }
    }

    public var unit: Unit {
        switch self {
        case .sugars, .saturates, .monounsaturates, .polyunsaturates, .omega3, .omega6, .fiber, .salt:
            .grams
        case .vitaminA, .biotin, .folate, .vitaminB12, .vitaminD, .vitaminK, .iodine, .selenium:
            .micrograms
        default:
            .milligrams
        }
    }

    /// A day's reference intake for an adult on EU labels (Regulation 1169/2011, annex XIII), and EFSA's
    /// adequate intake for fibre. `nil` where neither states one.
    public var dailyReference: Double? {
        switch self {
        case .saturates: 20
        case .sugars: 90
        case .salt: 6
        case .fiber: 25
        case .vitaminA: 800
        case .vitaminB1: 1.1
        case .vitaminB3: 16
        case .vitaminB5: 6
        case .vitaminB2, .vitaminB6: 1.4
        case .biotin: 50
        case .folate: 200
        case .vitaminB12: 2.5
        case .vitaminC: 80
        case .vitaminD: 5
        case .vitaminE: 12
        case .vitaminK: 75
        case .calcium: 800
        case .copper: 1
        case .iodine: 150
        case .iron: 14
        case .magnesium: 375
        case .phosphorus: 700
        case .potassium: 2000
        case .selenium: 55
        case .zinc: 10
        case .monounsaturates, .polyunsaturates, .omega3, .omega6, .cholesterol, .caffeine: nil
        }
    }

    /// Whether the reference is a level to stay under instead of one to reach.
    public var isLimited: Bool {
        [.saturates, .sugars, .salt].contains(self)
    }
}
