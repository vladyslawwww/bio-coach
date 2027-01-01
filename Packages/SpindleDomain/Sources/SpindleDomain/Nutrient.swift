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
}
