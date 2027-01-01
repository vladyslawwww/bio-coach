import Foundation

/// Which printed column is the one for 100 g or 100 ml.
struct NutritionColumns {
    let basis: NutritionLabel.Basis
    private let index: Int
    private let count: Int

    private static let amount = #"(?<![\d.,])\d+(?:[.,]\d+)? ?(?:g|ml|г|мл)(?!\p{L})"#
    private static let servingWord = #"(?:porcj|serving|portion|порці)\p{L}*"#

    /// Whether the numbers under this row are for a serving only.
    static func isServingHeading(_ row: NutritionRow) -> Bool {
        LabelText.contains(servingWord, in: row.heading)
    }

    init?(_ row: NutritionRow) {
        // "Net weight 100 g" says nothing about the table.
        let pack = #"(?<!\p{L})(?:net|netto|masa|weight|gewicht|fullmenge|нетто|маса|вага)(?!\p{L})"#
        guard !LabelText.contains(pack, in: row.heading) else { return nil }
        // "30 g serving", or "serving (30 g)".
        let before = #"(?!100 ?\p{L})\#(Self.amount) \#(Self.servingWord)"#
        let after = #"\#(Self.servingWord)(?: ?\(?\#(Self.amount))?"#
        let columns = LabelText.matches("\(before)|\(after)|\(Self.amount)", in: row.heading).map { $0[0] }
        let hundreds = columns.indices.filter {
            LabelText.contains(#"(?<!\d)100 ?(?:g|ml|г|мл)$"#, in: columns[$0])
        }
        guard hundreds.count == 1 else { return nil }
        index = hundreds[0]
        count = columns.count
        basis = columns[index].hasSuffix("l") || columns[index].hasSuffix("л") ? .milliliters : .grams
    }

    /// Nil when the text has more or fewer numbers than the table has columns, or states a range.
    func value(of field: NutritionLabel.Field, in printed: String) -> Double? {
        // An apostrophe groups thousands, and the ends of a range are not two columns.
        let text = printed.replacingOccurrences(
            of: #"(?<=\d)['’‘ʼ´`](?=\d{3}(?!\d))"#, with: "", options: .regularExpression
        )
        guard !LabelText.contains(#"\d ?[-–—−~] ?\d"#, in: text) else { return nil }
        let numbers = field == .energyKcal ? Self.energies(in: text) : Self.weights(in: text)
        return numbers.count == count ? numbers[index] : nil
    }

    private static func energies(in text: String) -> [Double?] {
        // "kJ 250 kcal 60" states each unit before its number.
        let unit = "(?:k[jJ]|kcal|кдж|ккал)"
        if LabelText.contains(#"^[^\d]*\#(unit)[^\p{L}\d/]{0,3}\d"#, in: text), !LabelText.contains(
            "\(unit) ?/ ?\(unit)",
            in: text
        ) {
            let stated = { (unit: String) in
                LabelText.matches(
                    #"(?:\#(unit))[^\p{L}\d]{0,3}(\d{1,2} \d{3}|\d+(?:[.,]\d{1,2})?)(?![\d.,])"#,
                    in: text
                )
                .map { number($0[1]) }
            }
            let kilocalories = stated("kcal|ккал")
            return kilocalories.isEmpty ? stated("kj|кдж")
                .map { $0.map { ($0 / 4.184).rounded() } } : kilocalories
        }
        // "1500 kJ / 358 kcal", or "(kJ/kcal) 1500/358" with the units in front.
        let number = #"(?<![\p{L}\d.,])(\d{1,2} \d{3}|\d+(?:[.,]\d{1,2})?)"#
        let kilocalories = LabelText.matches("\(number) ?(?:kcal|ккал)", in: text)
        if !kilocalories.isEmpty {
            return kilocalories.map { self.number($0[1]) }
        }
        let pairs = LabelText.matches(#"\#(number) ?/ ?(\d+)(?![\p{L}\d])"#, in: text)
        if !pairs.isEmpty, LabelText.contains("k[jJ] ?/ ?kcal|кдж ?/ ?ккал", in: text) {
            return pairs.map { self.number($0[2]) }
        }
        return LabelText.matches("\(number) ?(?:kj|кдж)", in: text)
            .map { self.number($0[1]).map { ($0 / 4.184).rounded() } }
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
