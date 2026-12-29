import Foundation

/// Beverage category with an evidence-inspired effective hydration multiplier.
public enum BeverageKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case water
    case sparkling
    case electrolytes
    case tea
    case coffee
    case milk

    public var id: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .water: "Water"
        case .sparkling: "Sparkling"
        case .electrolytes: "Electrolytes"
        case .tea: "Tea"
        case .coffee: "Coffee"
        case .milk: "Milk / Shake"
        }
    }

    public var systemImage: String {
        switch self {
        case .water: "drop.fill"
        case .sparkling: "bubbles.and.sparkles.fill"
        case .electrolytes: "bolt.fill"
        case .tea: "cup.and.saucer.fill"
        case .coffee: "mug.fill"
        case .milk: "takeoutbag.and.cup.and.straw.fill"
        }
    }

    /// Fraction of ingested volume counted toward net daily hydration.
    public var hydrationFactor: Double {
        switch self {
        case .water, .sparkling: 1.00
        case .electrolytes: 1.10
        case .milk: 1.05
        case .tea: 0.95
        case .coffee: 0.80
        }
    }

    public var hydrationPercent: Int {
        Int((hydrationFactor * 100).rounded())
    }

    public func effectiveMillilitres(rawAmount: Int) -> Int {
        guard rawAmount > 0 else { return 0 }
        return max(1, Int((Double(rawAmount) * hydrationFactor).rounded()))
    }
}
