import Foundation

/// What a supplement's label says. Anything the label does not state clearly is nil.
public struct SupplementLabel: Equatable, Sendable {
    public let name: String?
    public let brand: String?
    /// Dose per serving, formatted without a unit.
    public let amount: String?
    /// "g", "mg", "µg" or "IU".
    public let unit: String?
    /// Each substance with its amount, when the product has more than one.
    public let ingredients: [String]

    /// Nil when the text names no supplement.
    public init?(_ scan: LabelScan) {
        let rows = scan.rows.filter { $0.confidence >= Self.minimumConfidence }.map(LabelLine.init)
        guard let main = Self.mainSubstance(rows) else { return nil }
        name = main.name
        brand = SupplementSubstance.brands.first { brand in
            rows.contains { LabelText.contains(brand.pattern, in: $0.text) }
        }?.name
        let dose = Self.dose(of: main, in: rows)
        amount = dose.map(Self.formatted)
        unit = dose?.unit.rawValue
        let others = rows.flatMap(\.mentions).map(\.substance).reduce(into: [SupplementSubstance]()) {
            if !$0.contains($1) {
                $0.append($1)
            }
        }
        ingredients = others.count < 2 ? [] : others.compactMap { substance in
            Self.dose(of: substance, in: rows)
                .map { "\(substance.name) \(Self.formatted($0)) \($0.unit.rawValue)" }
        }
    }

    private static let minimumConfidence = 0.3
    /// More than this is the pack, not a serving.
    private static let largestServing = 60.0

    /// A product under a large unknown brand is still larger than this part of it. A table row is not.
    private static let smallestTitle = 0.7

    /// The product is named in the tallest text. A table of many substances in one size names none of them.
    private static func mainSubstance(_ rows: [LabelLine]) -> SupplementSubstance? {
        let named = rows.filter { !$0.mentions.isEmpty }
        guard let tallest = named.map(\.height).max() else { return nil }
        let titles = named.filter { $0.height >= tallest * 0.85 }
        guard let title = titles.first, title.namesItsSubstance else { return nil }
        let above = rows.prefix { $0.mentions.isEmpty }.filter { $0.height >= tallest * 0.85 }
        let unknown = above.flatMap(\.unknownWords)
        guard !rows.contains(where: { $0.states(amountOf: unknown) }) else { return nil }
        let prominent = titles.flatMap(\.mentions).map(\.substance)
        if let multi = prominent.first(where: { $0.name == "Multivitamin" }) {
            return multi
        }
        // "Ginseng" in large print above "Vitamin C 80 mg" is a product this app does not know.
        guard !rows.contains(where: { $0.namesUnknownThing && tallest < $0.height * smallestTitle }) else {
            return nil
        }
        let distinct = Set(prominent.map(\.name))
        return distinct.count <= 2 ? prominent.first : nil
    }

    /// Nil unless the label ties one active amount to one serving. A wrong dose is worse than an empty field.
    private static func dose(of substance: SupplementSubstance, in rows: [LabelLine]) -> LabelAmount? {
        guard measuresOneServing(rows) else { return nil }
        guard substance.name == "Omega-3" else { return statedDose(of: substance, in: rows) }
        // On the front "1000 mg" is often the weight of the oil. Only the table can tell.
        let fronts = rows.contains(where: \.namesOil) ? headlines(of: substance, in: rows) : []
        return statedDose(of: substance, in: rows, ignoring: fronts)
            .flatMap { isOmega3($0, in: rows) ? $0 : nil }
    }

    /// The tallest rows that name the substance, or the first one when all are as tall.
    private static func headlines(of substance: SupplementSubstance, in rows: [LabelLine]) -> [Int] {
        let named = rows.indices.filter { index in
            !rows[index].namesOil && rows[index].mentions.contains { $0.substance == substance }
        }
        let tall = (named.map { rows[$0].height }.max() ?? 0) * 0.85
        let fronts = named.filter { rows[$0].height >= tall }
        return fronts.count == named.count ? Array(named.prefix(1)) : fronts
    }

    /// Whether the label shows that the amount is the omega-3 itself: less than the oil, and mostly EPA and
    /// DHA.
    private static func isOmega3(_ dose: LabelAmount, in rows: [LabelLine]) -> Bool {
        guard let weight = dose.micrograms else { return false }
        let oil = rows.compactMap(\.oilMicrograms).min()
        guard oil.map({ weight < $0 }) ?? !rows.contains(where: \.namesOil) else { return false }
        // A row printed twice counts once.
        let acids = Dictionary(rows.map { ($0.text, $0.acidMicrograms) }) { first, _ in first }.values
            .joined()
        return acids.isEmpty ? oil != nil : (weight * 0.75 ... weight * 1.05).contains(acids.reduce(0, +))
    }

    /// Whether the amounts are for what is taken at once, and not for 1 ml of a 0.5 ml serving. Every
    /// quantity
    /// on the label has to agree, and what an amount is stated for has to be the serving in the same unit or
    /// one printed beside it, as in "20 drops (0.5 ml)".
    private static func measuresOneServing(_ rows: [LabelLine]) -> Bool {
        // "Serving size: 3 gummies" and "Amount per 2 gummies".
        guard Set(rows.flatMap(\.severalUnits)).count <= 1 else { return false }
        let isHeading = [false] + rows.dropLast().map { $0.statesServing && $0.quantities.isEmpty }
        let quantities = zip(rows, isHeading).map { row, followsHeading in
            (
                row: row,
                stated: row.quantities,
                isServing: row.statesServing || followsHeading && row.isOnlyAQuantity
            )
        }.filter { !$0.stated.isEmpty }
        let counts = Dictionary(
            grouping: quantities.reduce(into: Set()) { $0.formUnion($1.stated) },
            by: \.unit
        )
        guard counts.allSatisfy({ $0.value.count == 1 }) else { return false }
        var same = quantities.filter(\.isServing)
            .reduce(into: Set<LabelQuantity>()) { $0.formUnion($1.stated) }
        guard !same.isEmpty else { return true }
        // A weight or volume alone can be the pack or the dose, unless it is as small as a serving of drops.
        var bases = quantities.filter { quantity in
            !quantity.isServing && !(quantity.row.isOnlyAQuantity
                && quantity.stated.allSatisfy { $0.unit == "g" || $0.unit == "ml" && $0.count > 15 })
        }.map(\.stated)
        while let index = bases.firstIndex(where: { !$0.isDisjoint(with: same) }) {
            same.formUnion(bases.remove(at: index))
        }
        return bases.isEmpty
    }

    private static func statedDose(
        of substance: SupplementSubstance,
        in rows: [LabelLine],
        ignoring fronts: [Int] = []
    ) -> LabelAmount? {
        let hasPer100Column = rows.contains(where: \.describesPer100)
        let takesSeveral = rows.contains(where: \.describesSeveralUnits)
        // A separate "per tablet" or "1 tablet" heading can apply to any column, even after the dose in OCR
        // order.
        if takesSeveral, rows.contains(where: \.isOneUnitHeading) {
            return nil
        }
        let usable = rows.indices.filter { !fronts.contains($0) }.map { rows[$0] }.filter { row in
            !row.describesPack && !row.describesPer100
                && !(takesSeveral && row.describesOneUnit)
                // Without column positions, a bare number beside a per 100 g column could belong to it.
                && (!hasPer100Column || row.describesServing)
        }
        let beside = usable.flatMap { $0.amounts(of: substance) }.filter(isServing)
        if !beside.isEmpty {
            return agreed(beside, for: substance)
        }
        guard fronts.isEmpty else { return nil }
        // One named product: an amount per serving or capsule is its dose, unless the product is a salt.
        let tallest = rows.filter { !$0.isBrandOnly && !$0.isOnlyADose }.map(\.height).max() ?? 0
        let hasEarlierUnknownTitle = rows.prefix(while: { $0.mentions.isEmpty }).contains {
            !$0.isBrandOnly && !$0.describesServing && !$0.describesPack && !$0.holdsWholeDose
        }
        guard
            // The serving of a table with two columns weighs more than the substance in it.
            !hasPer100Column,
            !hasEarlierUnknownTitle,
            Set(rows.flatMap(\.mentions).map(\.substance.name)).count == 1,
            let title = rows.first(where: { !$0.mentions.isEmpty }), title.isTitle,
            title.height >= tallest * 0.85,
            !(substance.isMineral && rows.contains(where: \.namesSalt))
        else { return nil }
        // Of a product in capsules, "Porcja 4,8 g" is what the capsules weigh.
        let isSwallowed = rows.contains(where: \.describesSwallowing)
        let perServing = usable
            .filter { $0.sharesPanel(with: title) && $0.describesServing && !$0.describesCapsuleWeight }
            .filter { !isSwallowed || $0.statesContent || $0.describesSwallowing }
            .filter { substance.isDosedByWeight || !$0.describesServingWeight }
        // On the front of a pack the dose stands under the name.
        let underName = takesSeveral ? [] : zip(rows, rows.dropFirst())
            .filter { !$0.mentions.isEmpty && $0.sharesPanel(with: $1) && $1.isOnlyADose }.map(\.1)
        let stated = (perServing + underName).flatMap(\.amounts)
            .filter { isServing($0) && ($0.unit != .grams || substance.isDosedByWeight) }
        return agreed(stated, for: substance)
    }

    private static func isServing(_ amount: LabelAmount) -> Bool {
        guard let value = amount.value else { return true }
        return value > 0 && (amount.unit != .grams || value <= largestServing)
    }

    /// The one dose every mention states, or nil when they differ. International units win over the same dose
    /// by weight.
    private static func agreed(_ amounts: [LabelAmount], for substance: SupplementSubstance) -> LabelAmount? {
        guard amounts.allSatisfy({ $0.value != nil && isPlausible($0, for: substance) }) else { return nil }
        let units = amounts.filter { $0.unit == .internationalUnits }
        let weights = amounts.filter { $0.unit != .internationalUnits }
        guard
            units.allSatisfy({ $0 == units.first }),
            weights.allSatisfy({ $0.micrograms == weights.first?.micrograms })
        else { return nil }
        guard let unit = units.first else { return weights.first }
        if let weight = weights.first?.micrograms {
            // Only Vitamin D has a single fixed IU-to-weight ratio (40 IU per microgram).
            guard
                substance.name.hasPrefix("Vitamin D"),
                let value = unit.value,
                abs(weight * 40 - value) <= value * 0.05
            else { return nil }
        }
        return unit
    }

    /// 500 mg of a vitamin sold in micrograms is another number on the label.
    private static func isPlausible(_ amount: LabelAmount, for substance: SupplementSubstance) -> Bool {
        let isTiny = ["Vitamin B12", "Vitamin D", "Vitamin K", "Iodine", "Selenium", "Chromium"]
            .contains(where: substance.name.hasPrefix)
        return !isTiny || (amount.micrograms ?? 0) <= 10000
    }

    private static func formatted(_ amount: LabelAmount) -> String {
        (amount.value ?? 0).formatted(.number.grouping(.never).precision(.fractionLength(0 ... 6))
            .locale(Locale(identifier: "en_US_POSIX")))
    }
}
