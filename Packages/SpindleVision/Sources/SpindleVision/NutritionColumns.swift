import Foundation

/// Which printed column is the one for 100 g or 100 ml.
struct NutritionColumns {
    let basis: NutritionLabel.Basis
    private let index: Int
    private let count: Int

    static let amount = #"(?<![\d.,])\d+(?:[.,]\d+)? ?(?:g|ml|г|мл)(?!\p{L})"#
    static let servingWord = #"(?:porcj|serving|portion|порці)\p{L}*"#

    init?(_ row: NutritionRow) {
        guard !NutritionHeading(row).isPackWeight else { return nil }
        // "30 g serving", or "serving (30 g)".
        let before = #"(?!100 ?\p{L})\#(Self.amount) \#(Self.servingWord)"#
        let after = #"\#(Self.servingWord)(?: ?\(?\#(Self.amount))?"#
        let columns = LabelText.matches("\(before)|\(after)|\(Self.amount)", in: row.heading).map { $0[0] }
        let hundreds = columns.indices.filter {
            LabelText.contains("\(NutritionHeading.hundred)$", in: columns[$0])
        }
        guard hundreds.count == 1 else { return nil }
        index = hundreds[0]
        count = columns.count
        basis = columns[index].hasSuffix("l") || columns[index].hasSuffix("л") ? .milliliters : .grams
    }

    private static let range = #"\d ?[-–—−~] ?\d"#

    /// "<0,1 g" and "-57 kcal", but not "białko - 12 g" or "<1%".
    private static let bound = #"(?<!\p{L})[-–—−]\d|"#
        + #"(?:[<>≤≥]|less than|under|mniej niz|ponizej|weniger als|unter|менше(?: ніж)?) ?"#
        + #"\d++(?:[.,]\d++)?+(?! ?%)"#

    /// Nil when the text has more or fewer numbers than the table has columns, or states no exact number.
    func value(of field: NutritionLabel.Field, in printed: String) -> Double? {
        // An apostrophe groups thousands, and the ends of a range are not two columns.
        let text = printed.replacingOccurrences(
            of: #"(?<=\d)['’‘ʼ´`](?=\d{3}(?!\d))"#, with: "", options: .regularExpression
        )
        guard !LabelText.contains("\(Self.range)|\(Self.bound)", in: text) else { return nil }
        let numbers = field == .energyKcal ? Self.energies(in: text) : Self.weights(in: text)
        return numbers.count == count ? numbers[index] : nil
    }

    /// Kilocalories, from kilojoules where only those are printed. Where both are, a pair that disagrees has
    /// lost a digit or comma: "80 kJ / 191 kcal" is 19.1.
    private static func energies(in text: String) -> [Double?] {
        // "35 8 kcal" lost a digit or its comma.
        guard !LabelText.contains(#"\d \d{1,2}(?:[.,]\d+)? ?(?:kj|kcal|кдж|ккал)"#, in: text)
        else { return [] }
        // Each line can put its unit before or after the number.
        let stated = text.split(separator: "\n").map { statedEnergies(in: String($0)) }
        let (kilocalories, kilojoules) = (stated.flatMap(\.0), stated.flatMap(\.1))
        // One that is printed but cannot be read cannot confirm the other.
        if !LabelText.contains("kcal|ккал", in: text) {
            return kilojoules.map { $0.map { ($0 / 4.184).rounded() } }
        }
        if !LabelText.contains("kj|кдж", in: text) {
            return kilocalories
        }
        guard kilocalories.count == kilojoules.count else { return [] }
        return zip(kilocalories, kilojoules).map { stated, joules in
            guard let stated, let joules else { return nil }
            // Packs work out the two apart, from rounded factors.
            return abs(stated - joules / 4.184) <= max(2, 0.08 * stated) ? stated : nil
        }
    }

    /// The rest of a number that came apart: "kcal 35 8", but not "kcal 358 18%" or a next column.
    private static let split = #" \d{1,2}(?:[.,]\d{1,2})?(?![\d.,]| \d{3}| ?[/%])"#

    private static func statedEnergies(in text: String) -> ([Double?], [Double?]) {
        if statesUnitsFirst(text) {
            return (numbers(after: "kcal|ккал", in: text), numbers(after: "kj|кдж", in: text))
        }
        // "1500 kJ / 358 kcal", or "(kJ/kcal) 1500/358" with the units in front.
        let printed = #"(?<![\p{L}\d.,])(\d{1,2}[ .,]\d{3}(?!\d)|\d+(?:[.,]\d{1,2})?)"#
        let pairs = LabelText.matches(
            #"\#(printed) ?/ ?(\d+(?:[.,]\d{1,2})?)(?![\p{L}\d]|[.,]\d|\#(split))"#,
            in: text
        )
        if !pairs.isEmpty, LabelText.contains("k[jJ] ?/ ?kcal|кдж ?/ ?ккал", in: text) {
            return (pairs.map { energy($0[2]) }, pairs.map { energy($0[1]) })
        }
        func amounts(before unit: String) -> [Double?] {
            LabelText.matches("\(printed) ?(?:\(unit))", in: text).map { energy($0[1]) }
        }
        return (amounts(before: "kcal|ккал"), amounts(before: "kj|кдж"))
    }

    /// "kJ 250 kcal 60", but not "kJ/kcal 250/60".
    private static func statesUnitsFirst(_ text: String) -> Bool {
        let unit = "(?:kj|kcal|кдж|ккал)"
        return LabelText.contains(#"^[^\d]*\#(unit)[^\p{L}\d/]{0,3}\d"#, in: text)
            && !LabelText.contains("\(unit) ?/ ?\(unit)", in: text)
    }

    private static func numbers(after unit: String, in text: String) -> [Double?] {
        LabelText.matches(
            #"(?:\#(unit))[^\p{L}\d]{0,3}(\d{1,2}[ .,]\d{3}|\d+(?:[.,]\d{1,2})?)(?![\d.,]|\#(split))"#,
            in: text
        )
        .map { energy($0[1]) }
    }

    /// "1,498" is over a thousand, as no pack states energy to three decimals.
    private static func energy(_ text: String) -> Double? {
        let isGrouped = LabelText.contains(#"^[1-9]\d?[.,]\d{3}$"#, in: text)
        return number(isGrouped ? text.filter(\.isNumber) : text)
    }

    private static func weights(in text: String) -> [Double?] {
        // "Fat (g) 1,2" and "Жири, г 1,2" state the unit once, in front.
        if LabelText.contains(#"^[^\d]*[(,\[] ?(g|г)(?!\p{L})"#, in: text) {
            return LabelText.matches(#"(?<![\p{L}\d.,])(\d+(?:[.,]\d+)?)(?![\d.,]| ?%)"#, in: text)
                .map { number($0[1]) }
        }
        // "12 5 g" lost its comma.
        guard !LabelText.contains(#"\d \d{1,2}(?:[.,]\d+)? ?(?:g|г|mg|мг)(?!\p{L})"#, in: text)
        else { return [] }
        return LabelAmount.all(in: text).filter { $0.unit != .internationalUnits }
            .map { $0.micrograms.map { $0 / 1_000_000 } }
    }

    private static func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: "."))
    }
}
