/// What a printed line says the numbers near it are for.
struct NutritionHeading {
    private static let hundred = #"100 ?(?:g|ml|г|мл)(?!\p{L})"#

    private let row: NutritionRow

    init(_ row: NutritionRow) {
        self.row = row
    }

    /// "Net weight 100 g" says nothing about the table.
    var isPackWeight: Bool {
        LabelText.contains(
            #"(?<!\p{L})(?:net|netto\p{L}*|net weight|fullmenge|inhalt|zawartosc|нетто|вміст)(?!\p{L})|℮"#,
            in: row.heading
        )
    }

    /// "Per 100 g", "nutrition 100 g", "100 g contains", or a line with more than one column.
    var namesTable: Bool {
        let introduced = #"(?<!\p{L})(?:per|pro|je|w|na|in|pour|на|в|у|за)(?: ca\.?)? ?:? ?"# + Self.hundred
        let contains = "^[^\\p{L}\\d]*" + Self.hundred
            + #" (?:\p{L}+ ){0,2}(?:zawier|enthalt|contain|містит|міститься)"#
        let nutrition = "nutri|typical|wartosc|odzywcz|nahrwert|харчов|пожив|енергет"
        let amounts = "\(NutritionColumns.servingWord)|\(NutritionColumns.amount)"
        return LabelText.matches(amounts, in: row.heading).count > 1
            || LabelText.contains("\(introduced)|\(contains)|\(nutrition)", in: row.heading)
    }

    /// Nothing but the amount.
    var isBare: Bool {
        LabelText.contains(#"^[^\p{L}\d]*"# + Self.hundred + #"[^\p{L}\d]*$"#, in: row.heading)
    }

    /// "Per bar", "each bar", "1 baton zawiera" or "(40 g)": the numbers under it are not for 100 g.
    var isForAnItem: Bool {
        let one = #"(?:1|one|each|jed\p{L}+|ein\p{L}*|одн\p{L}+|один|кожн\p{L}+)"#
        let item = #"(?<!\p{L})(?:per|pro|je|na|w|на|в|у|за) \p{L}{3}|(?<![\p{L}\d.,])\#(one) \p{L}{3}"#
        if LabelText.contains("\(NutritionColumns.servingWord)|\(item)", in: row.heading) {
            return true
        }
        let otherAmount = #"(?!100 ?\p{L})"# + NutritionColumns.amount
        return !isPackWeight && LabelText.contains(otherAmount, in: row.beforeFirstMention)
    }
}

extension NutritionColumns {
    /// The columns of the table that starts at `start`, unless it may be for something other than 100 g.
    static func nearest(in rows: [NutritionRow], to start: Int) -> Self? {
        var bare: Self?
        for index in rows[...start].indices.reversed() {
            let heading = NutritionHeading(rows[index])
            let columns = Self(rows[index])
            if heading.namesTable, let columns {
                return columns
            }
            if heading.isForAnItem {
                return nil
            }
            // A lone "100 g" can be the weight of the pack: only next to the table, and with no item above
            // it.
            if heading.isBare, index >= start - 1 {
                bare = bare ?? columns
            }
        }
        return bare ?? below(rows[(start + 1)...])
    }

    /// Some packs print what the numbers are for under the table. A heading there can also start a second
    /// table, and then the first one is for something else.
    private static func below(_ rows: ArraySlice<NutritionRow>) -> Self? {
        guard
            let index = rows.firstIndex(where: { NutritionHeading($0).namesTable && Self($0) != nil }),
            !rows[index...].contains(where: \.statesEnergy)
        else { return nil }
        return Self(rows[index])
    }
}
