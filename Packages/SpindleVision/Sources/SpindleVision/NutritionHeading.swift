/// What a printed line says the numbers near it are for.
struct NutritionHeading {
    private let text: String

    init(_ row: NutritionRow) {
        text = row.heading
    }

    /// "Net weight 100 g" says nothing about the table.
    var isPackWeight: Bool {
        LabelText.contains(
            #"(?<!\p{L})(?:net|netto\p{L}*|masa|weight|gewicht|fullmenge|inhalt|zawartosc|contains|contents"#
                + #"|нетто|маса|вага|вміст)(?!\p{L})|℮"#,
            in: text
        )
    }

    /// "Per 100 g", "nutrition 100 g", or a line with more than one column.
    var namesTable: Bool {
        let introduced = #"(?<!\p{L})(?:per|pro|je|w|na|in|a|на|в|у|за)(?: ca\.?)? ?:? ?"#
            + #"100 ?(?:g|ml|г|мл)(?!\p{L})"#
        let nutrition = #"nutri|typical|wartosc|odzywcz|nahrwert|харчов|пожив|енергет"#
        let amounts = LabelText.matches(
            "\(NutritionColumns.servingWord)|\(NutritionColumns.amount)",
            in: text
        )
        return amounts.count > 1 || LabelText.contains("\(introduced)|\(nutrition)", in: text)
    }

    /// Nothing but the amount.
    var isBare: Bool {
        LabelText.contains(#"^[^\p{L}\d]*100 ?(?:g|ml|г|мл)[^\p{L}\d]*$"#, in: text)
    }

    /// "Per bar", "na 1 ciastko" or "(40 g)": the numbers under it are for that and not for 100 g.
    var isForAnItem: Bool {
        guard !isPackWeight else { return false }
        let item = #"(?<!\p{L})(?:per|pro|je|na|w|на|в|у|за) "#
            + #"(?:(?:1|one|jed\p{L}+|ein\p{L}*|одн\p{L}+) )?\p{L}{3}"#
        return LabelText.contains(
            "\(NutritionColumns.servingWord)|\(item)|\(NutritionColumns.amount)",
            in: text
        )
    }
}

extension NutritionColumns {
    /// The heading nearest above the table, or one printed after it when nothing above says what the numbers
    /// are for.
    static func nearest(in rows: [NutritionRow], to start: Int) -> NutritionColumns? {
        for index in rows[...start].indices.reversed() {
            let heading = NutritionHeading(rows[index])
            if let columns = NutritionColumns(rows[index]) {
                // A lone "100 g" farther away can be the weight of the pack.
                if heading.namesTable || (heading.isBare && index >= start - 1) {
                    return columns
                }
            } else if heading.isForAnItem {
                return nil
            }
        }
        return rows[start...].lazy.filter { NutritionHeading($0).namesTable }
            .compactMap(Self.init).first
    }
}
