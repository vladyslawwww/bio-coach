/// What a printed line says the numbers near it are for.
struct NutritionHeading {
    static let hundred = #"(?<![\d.,])100 ?(?:g|ml|г|мл)(?!\p{L})"#
    private static let otherAmount = #"(?<![\d.,])(?!100 ?(?:g|ml|г|мл)(?!\p{L}))"# + NutritionColumns.amount

    private static let contains = "(?:zawier|enthalt|contain|міст|мист)"
    private static let packContains =
        #"(?<!\p{L})(?:pack\p{L}*|opakowan\p{L}*|упаковк\p{L}*) (?:\p{L}+ ){0,2}"# + contains
    private static let preposition = #"(?<!\p{L})(?:per|pro|je|w|na|in|pour|po|на|в|у|за)(?: ca\.?)? ?:? ?"#
    static let nutrition = "nutri|typical|wartosc|odzywcz|nahrwert|харчов|пожив|енергет"

    private let row: NutritionRow

    init(_ row: NutritionRow) {
        self.row = row
    }

    /// "Net weight 100 g" or "Pack contains 50 g" says nothing about the table.
    var isPackWeight: Bool {
        LabelText.contains(
            #"(?<!\p{L})(?:net|netto\p{L}*|net weight|fullmenge|inhalt|zawartosc|нетто|вміст)(?!\p{L})|℮|"#
                + Self.packContains,
            in: row.heading
        )
    }

    /// A pack-weight footer ends the table, while "Zawartość białka 12 g" is still a row of it.
    var endsAtPackWeight: Bool {
        isPackWeight && (
            row.beforeFirstMention == row.text || LabelText.contains(NutritionColumns.amount, in: row.heading)
        )
    }

    /// "Per 100 g", "nutrition 100 g", "100 g contains", or a line with more than one column.
    var namesTable: Bool {
        let introduced = Self.preposition + Self.hundred
        let contains = "^[^\\p{L}\\d]*" + Self.hundred
            + #" (?:\p{L}+ ){0,2}"# + Self.contains
        let amounts = "\(NutritionColumns.servingWord)|\(NutritionColumns.amount)"
        return LabelText.matches(amounts, in: row.heading).count > 1
            || LabelText.contains("\(introduced)|\(contains)|\(Self.nutrition)", in: row.heading)
    }

    /// Nothing but the amount.
    var isBare: Bool {
        LabelText.contains(#"^[^\p{L}\d]*"# + Self.hundred + #"[^\p{L}\d]*$"#, in: row.heading)
    }

    /// "Per bar", "half a pizza contains", "1 baton zawiera" or "(40 g)": the numbers under it are not for
    /// 100 g.
    var isForAnItem: Bool {
        namesAnItem
            || !isPackWeight && LabelText.contains(Self.otherAmount, in: row.beforeFirstMention)
    }

    /// Like `isForAnItem`, but a lone "40 g" can also be a number of the table, printed on its own line.
    var namesAnItem: Bool {
        // "W suchym miejscu" is only about storage, "wartość odżywcza w batonie" is about the numbers. "W
        // tym"
        // means "of which".
        let within = #"(?:na|w|на|в|у|за) (?!(?:tym|тому)(?!\p{L}))\p{L}{3}"#
        return Self.mentionsAnItem(row.heading)
            || LabelText.contains(
                "^\(within)|(?:\(Self.nutrition)).*(?: \(within)|\(Self.otherAmount))",
                in: row.heading
            )
            || LabelText.contains(
                #"\(\#(Self.otherAmount)\)"#,
                in: row.beforeFirstMention
            )
    }

    static func mentionsAnItem(_ text: String) -> Bool {
        let share = #"(?:1 ?/ ?\d|[½⅓¼⅔¾]|half|pol\p{L}*|halb\p{L}*|polow\p{L}*|пів\p{L}*|полов\p{L}*)"#
        let one = #"(?:1|one|each|jed\p{L}+|ein\p{L}*|одн\p{L}+|один|кожн\p{L}+)"#
        let items = [
            NutritionColumns.servingWord,
            #"(?<!\p{L})(?:per|pro|je) \p{L}{3}"#,
            #"(?<![\p{L}\d.,])\#(one) (?!(?:kcal|ккал|кдж)(?!\p{L}))\p{L}{3}"#,
            #"(?<![\p{L}\d.,/])\#(share)(?![\p{L}\d])"#,
            #"(?<![\p{L}\d.,])\d+ \p{L}{3,} \#(contains)"#,
            preposition + otherAmount,
            otherAmount + #" (?:\p{L}+ ){0,2}"# + contains,
            packContains,
            #"(?<!\p{L})(?:net|netto\p{L}*|net weight|fullmenge|inhalt|нетто)(?!\p{L})|℮"#,
        ]
        return LabelText.contains(items.joined(separator: "|"), in: text)
    }
}

/// The rows that state the numbers of one table, and which column of it is for 100 g.
struct NutritionTable {
    let columns: NutritionColumns
    /// From the heading to the next one, which can be for a bar, or for the same food once prepared.
    let rows: ArraySlice<NutritionRow>

    /// Finds the heading over the row at `energy`. A heading under the numbers is never used: it can just as
    /// well start a second table, and then the first one is for a bar or half a pack.
    init?(in rows: [NutritionRow], around energy: Int) {
        guard let (start, columns) = Self.heading(over: energy, in: rows) else { return nil }
        let end = rows.indices.dropFirst(start + 1).first { index in
            let heading = NutritionHeading(rows[index])
            return heading.namesTable && NutritionColumns(rows[index]) != nil
                || heading.namesAnItem || heading.endsAtPackWeight
                // Over the energy, another "100 g" repeats the heading. Under it, it starts another table.
                || index > energy && LabelText.contains(NutritionHeading.hundred, in: rows[index].heading)
        }
        self.columns = columns
        self.rows = rows[start ..< (end ?? rows.endIndex)]
    }

    private static func heading(over energy: Int, in rows: [NutritionRow]) -> (Int, NutritionColumns)? {
        var bare: (Int, NutritionColumns)?
        for index in rows[...energy].indices.reversed() {
            let heading = NutritionHeading(rows[index])
            let columns = NutritionColumns(rows[index])
            if heading.namesTable, let columns {
                return (index, columns)
            }
            if heading.isForAnItem {
                return nil
            }
            // A lone "100 g" can be the weight of the pack: only next to the table, and with no item above
            // it.
            if heading.isBare, index >= energy - 1, bare == nil, let columns {
                bare = (index, columns)
            }
        }
        return bare
    }

    /// Each nutrient with the text that states its numbers.
    var statements: [(NutritionLabel.Field, String)] {
        var found: [(NutritionLabel.Field, String)] = []
        for index in rows.indices {
            let next = Array(rows[(index + 1)...].prefix(2))
            for statement in rows[index].statements(continuedBy: next) {
                // "Salt 0.1 g. Per bar: energy 200 kcal" goes on with numbers for something else.
                if NutritionHeading.mentionsAnItem(statement.1) {
                    return found
                }
                // "Energy 1500 kJ", "Energy 360 kcal": the second was compared with the first already.
                if let last = found.last, last.1.hasSuffix("\n" + statement.1) {
                    continue
                }
                found.append(statement)
            }
        }
        return found
    }
}
