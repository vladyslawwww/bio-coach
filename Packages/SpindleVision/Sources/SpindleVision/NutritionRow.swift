import Foundation

/// One printed line, with the places where it names a nutrient.
struct NutritionRow {
    private struct Mention {
        /// Nil for a nutrient that is recognised only so its number is not given to the one before it.
        let field: NutritionLabel.Field?
        let range: Range<String.Index>
    }

    let text: String
    private let mentions: [Mention]

    /// "Nutrition and energy value per 100 g:" is a title, unless the energy follows.
    private static let inTitle = #"[^\d]*"#
        + NutritionHeading.hundred
        + #"(?![^\p{L}]*\d ?(?:kj|kcal|кдж|ккал))"#

    private static let names: [(field: NutritionLabel.Field?, pattern: String)] = [
        (
            .energyKcal,
            "(?:wartosc energetyczna|energia|energy|energie|brennwert|енергетична|енергія|калоріиність)"
                + "(?!\(inTitle))"
        ),
        (.fat, #"tluszcz(?:e|u)?(?!\p{L})|fat(?!\p{L})|fett(?!\p{L})|жир(?:и|ів)?(?!\p{L})"#),
        (.saturates, "nasycon|saturat|gesattigt|насичен"),
        (.carbs, "weglowodan|carbohydrate|kohlenhydrat|вуглевод"),
        (.sugars, "cukr|sugar|zucker|цукр|цукор"),
        (.fiber, "blonnik|fibre|fiber|ballaststoff|клітковин|харчові волокна"),
        (.protein, "bialk|protein|eiwei|білк|білок"),
        (.salt, #"(?:sol|salt|salz|сіль)(?!\p{L})"#),
        (nil, #"\p{L}*(?:nienasycon|unsaturat|ungesattigt|ненасичен)|poliol|polyol|starch|skrobi|крохмал"#),
        (nil, #"sod(?:ium)?(?!\p{L})|натріи|witamin|vitamin|вітамін|wapn|calcium|кальціи"#),
    ]

    init(_ text: String) {
        self.text = text
        mentions = Self.names.flatMap { name in
            LabelText.ranges(#"(?<!\p{L})(?:\#(name.pattern))"#, in: text).compactMap { groups in
                groups[0].map { Mention(field: name.field, range: $0) }
            }
        }
        .sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    var statesEnergy: Bool {
        mentions.contains { $0.field == .energyKcal }
    }

    /// Where a table or a list names its columns.
    var heading: String {
        // Running text can state energy last, after the amounts of everything else.
        if LabelText.contains(NutritionHeading.hundred, in: beforeFirstMention) {
            return beforeFirstMention
        }
        // Ingredients can come before the title.
        let pattern = "(?:\(NutritionHeading.nutrition))[^\\d]*\(NutritionHeading.hundred)"
        let title = LabelText.ranges(pattern, in: text)
            .first?[0]
        if
            let end = title?.upperBound,
            !mentions.contains(where: { $0.field == .energyKcal && $0.range.lowerBound < end })
        {
            let next = mentions.first { $0.range.lowerBound >= end }
            return String(text[..<(next?.range.lowerBound ?? text.endIndex)])
        }
        let energy = mentions.first { $0.field == .energyKcal } ?? mentions.first
        return energy.map { String(text[..<$0.range.lowerBound]) } ?? text
    }

    var beforeFirstMention: String {
        mentions.first.map { String(text[..<$0.range.lowerBound]) } ?? text
    }

    /// What the line before can go on with: "1,2 g" or "1,2 g, w tym", but not "per 100 g" or a lone "100 g",
    /// which is a heading.
    var numbersOnly: String {
        let unit = #"(?:kj|kcal|mg|g|кдж|ккал|мг|г|ri|rws|nrv|gda)(?!\p{L})"#
        let ofWhich = "(?:w tym|of which|davon|з них|[ву] тому числі)"
        let numbers = #"^(?:[^\p{L}]|\#(unit))*(?:\#(ofWhich)[^\p{L}\d]*)?$"#
        let isHeading = LabelText.contains(
            #"^[^\p{L}\d]*\#(NutritionHeading.hundred)[^\p{L}\d]*$"#,
            in: beforeFirstMention
        )
        return !isHeading && LabelText.contains(numbers, in: beforeFirstMention) ? beforeFirstMention : ""
    }

    /// What the line says about energy, with the word in front or without it.
    private var energyPart: String {
        guard let first = mentions.first, first.field == .energyKcal else { return beforeFirstMention }
        let end = mentions.dropFirst().first?.range.lowerBound ?? text.endIndex
        return String(text[first.range.upperBound ..< end])
    }

    /// Each nutrient with the text up to the next one. The last may state its numbers on the following line.
    func statements(continuedBy next: [Self]) -> [(NutritionLabel.Field, String)] {
        // Ingredients can share a line with the heading of a list.
        let title = LabelText.ranges(NutritionHeading.hundred, in: heading).last?[0]?.upperBound
        let first = title.flatMap { end in mentions.firstIndex { $0.range.lowerBound >= end } } ?? 0
        return mentions.indices.dropFirst(first).compactMap { index in
            guard let field = mentions[index].field else { return nil }
            let isLast = index == mentions.count - 1
            let end = isLast ? text.endIndex : mentions[index + 1].range.lowerBound
            let own = String(text[mentions[index].range.upperBound ..< end])
            return (field, isLast ? Self.statement(of: field, own, continuedBy: next) : own)
        }
    }

    private static func statement(
        of field: NutritionLabel.Field, _ own: String, continuedBy next: [Self]
    ) -> String {
        let isStated = own.contains(where: \.isNumber)
        let statement = isStated ? own : own + " " + (next.first?.numbersOnly ?? "")
        let other = next.dropFirst(isStated ? 0 : 1).first?.energyPart
        guard field == .energyKcal, let other else { return statement }
        // Kilojoules and kilocalories on two lines are one pair, which has to agree. A line with both is
        // about
        // something else, such as the needs of an adult.
        let isPair = ["kj|кдж", "kcal|ккал"].allSatisfy { unit in
            LabelText.contains(unit, in: statement) != LabelText.contains(unit, in: other)
        }
        return isPair ? statement + "\n" + other : statement
    }
}
