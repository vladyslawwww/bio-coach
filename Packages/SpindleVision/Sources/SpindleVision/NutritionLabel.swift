import Foundation

/// The nutrition table on a pack, for 100 g or 100 ml. Anything the photo does not show clearly is left out.
public struct NutritionLabel: Equatable, Sendable {
    public enum Basis: Equatable, Sendable {
        case grams
        case milliliters
    }

    public enum Field: CaseIterable, Sendable {
        case energyKcal
        case fat, saturates, carbs, sugars, fiber, protein, salt
    }

    public let basis: Basis
    /// Energy in kcal and everything else in grams.
    public let values: [Field: Double]

    /// Nil without a column per 100 g or 100 ml, because a serving's numbers would be wrong for any other
    /// amount.
    public init?(_ scan: LabelScan) {
        let rows = scan.rows.filter { $0.confidence >= 0.3 }.map { NutritionRow(LabelText.folded($0.text)) }
        guard
            let energy = rows.firstIndex(where: \.statesEnergy),
            let table = NutritionTable(in: rows, around: energy)
        else { return nil }
        var found: [Field: Set<Double>] = [:]
        for (field, text) in table.statements {
            if let value = table.columns.value(of: field, in: text) {
                found[field, default: []].insert(value)
            }
        }
        // A label in several languages repeats its numbers. Numbers that differ cannot both be right.
        let agreed = found.compactMapValues { $0.count == 1 ? $0.first : nil }
        basis = table.columns.basis
        values = Self.plausible(agreed, for: basis)
        if values.isEmpty {
            return nil
        }
    }

    /// Drops what cannot be true for 100 g, which is usually a lost decimal comma. 100 ml of honey weighs 142
    /// g.
    private static func plausible(_ values: [Field: Double], for basis: Basis) -> [Field: Double] {
        let heaviest = basis == .grams ? 100.0 : 145
        var kept = values.filter { $0.value <= ($0.key == .energyKcal ? 910 : heaviest) }
        for (part, whole) in [(Field.saturates, Field.fat), (.sugars, .carbs)] {
            if let small = kept[part], let large = kept[whole], small > large {
                kept[part] = nil
                kept[whole] = nil
            }
        }
        let main = [Field.fat, .carbs, .protein]
        if main.compactMap({ kept[$0] }).reduce(0, +) > heaviest + 5 {
            main.forEach { kept[$0] = nil }
        }
        return kept
    }
}
