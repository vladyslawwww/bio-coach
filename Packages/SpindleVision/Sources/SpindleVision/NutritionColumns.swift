import Foundation

/// Which printed column is the one for 100 g or 100 ml.
struct NutritionColumns: Equatable {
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
            LabelText.contains(#"(?<![\d.,])100 ?(?:g|ml|г|мл)$"#, in: columns[$0])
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

    private static func energies(in text: String) -> [Double?] {
        if statesUnitsFirst(text) {
            let stated = numbers(after: "kcal|ккал", in: text)
            return stated.isEmpty
                ? numbers(after: "kj|кдж", in: text).map { $0.map(kilocalories(fromKilojoules:)) }
                : stated
        }
        // "1500 kJ / 358 kcal", or "(kJ/kcal) 1500/358" with the units in front.
        let printed = #"(?<![\p{L}\d.,])(\d{1,2} \d{3}|\d+(?:[.,]\d{1,2})?)"#
        let stated = LabelText.matches("\(printed) ?(?:kcal|ккал)", in: text)
        if !stated.isEmpty {
            return stated.map { number($0[1]) }
        }
        let pairs = LabelText.matches(#"\#(printed) ?/ ?(\d+(?:[.,]\d{1,2})?)(?![\p{L}\d]|[.,]\d)"#, in: text)
        if !pairs.isEmpty, LabelText.contains("k[jJ] ?/ ?kcal|кдж ?/ ?ккал", in: text) {
            return pairs.map { number($0[2]) }
        }
        return LabelText.matches("\(printed) ?(?:kj|кдж)", in: text)
            .map { number($0[1]).map(kilocalories(fromKilojoules:)) }
    }

    /// "kJ 250 kcal 60", but not "kJ/kcal 250/60".
    private static func statesUnitsFirst(_ text: String) -> Bool {
        let unit = "(?:kj|kcal|кдж|ккал)"
        return LabelText.contains(#"^[^\d]*\#(unit)[^\p{L}\d/]{0,3}\d"#, in: text)
            && !LabelText.contains("\(unit) ?/ ?\(unit)", in: text)
    }

    private static func numbers(after unit: String, in text: String) -> [Double?] {
        LabelText.matches(
            #"(?:\#(unit))[^\p{L}\d]{0,3}(\d{1,2} \d{3}|\d+(?:[.,]\d{1,2})?)(?![\d.,])"#, in: text
        )
        .map { number($0[1]) }
    }

    private static func kilocalories(fromKilojoules energy: Double) -> Double {
        (energy / 4.184).rounded()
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
