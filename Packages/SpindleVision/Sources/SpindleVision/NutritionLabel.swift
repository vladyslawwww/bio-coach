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
            let start = rows.firstIndex(where: \.statesEnergy),
            let columns = Self.columns(in: rows, around: start)
        else { return nil }
        var found: [Field: Set<Double>] = [:]
        for index in rows.indices.dropFirst(start) {
            let next = index + 1 < rows.count ? rows[index + 1].beforeFirstMention : ""
            for (field, text) in rows[index].statements(continuedBy: next) {
                if let value = columns.value(of: field, in: text) {
                    found[field, default: []].insert(value)
                }
            }
        }
        // A label in several languages repeats its numbers. Numbers that differ cannot both be right.
        let agreed = found.compactMapValues { $0.count == 1 ? $0.first : nil }
        basis = columns.basis
        values = Self.plausible(agreed)
        if values.isEmpty {
            return nil
        }
    }

    /// The heading nearest above the table, or one printed after it when nothing above says what the numbers
    /// are for.
    private static func columns(in rows: [NutritionRow], around start: Int) -> NutritionColumns? {
        for row in rows[...start].reversed() {
            if let columns = NutritionColumns(row) {
                return columns
            }
            if NutritionColumns.isServingHeading(row) {
                return nil
            }
        }
        return rows[start...].lazy.compactMap(NutritionColumns.init).first
    }

    /// Drops what cannot be true for 100 g, which is usually a lost decimal comma.
    private static func plausible(_ values: [Field: Double]) -> [Field: Double] {
        var kept = values.filter { $0.key == .energyKcal ? $0.value <= 910 : $0.value <= 100 }
        for (part, whole) in [(Field.saturates, Field.fat), (.sugars, .carbs)] {
            if let small = kept[part], let large = kept[whole], small > large {
                kept[part] = nil
                kept[whole] = nil
            }
        }
        let main = [Field.fat, .carbs, .protein]
        if main.compactMap({ kept[$0] }).reduce(0, +) > 105 {
            main.forEach { kept[$0] = nil }
        }
        return kept
    }
}
