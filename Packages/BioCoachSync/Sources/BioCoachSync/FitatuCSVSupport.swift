import Foundation

struct FitatuCSVRecord {
    let lineNumber: Int
    let fields: [String]
}

enum FitatuCSVTokenizer {
    static func tokenize(_ text: String, delimiter: Character) -> [FitatuCSVRecord] {
        var state = TokenizerState()
        let chars = Array(text)
        var idx = 0

        while idx < chars.count {
            let char = chars[idx]
            if state.inQuotes {
                idx = consumeQuoted(char: char, chars: chars, idx: idx, state: &state)
            } else {
                consumeUnquoted(char: char, delimiter: delimiter, state: &state)
                idx += 1
            }
        }
        state.finishRecordIfNeeded()
        return state.records
    }

    private static func consumeQuoted(
        char: Character,
        chars: [Character],
        idx: Int,
        state: inout TokenizerState
    ) -> Int {
        if char == "\"" {
            if idx + 1 < chars.count, chars[idx + 1] == "\"" {
                state.field.append("\"")
                return idx - 2
            }
            state.inQuotes = false
            return idx + 1
        }
        if char == "\n" {
            state.lineNumber += 1
        }
        state.field.append(char)
        return idx + 1
    }

    private static func consumeUnquoted(
        char: Character,
        delimiter: Character,
        state: inout TokenizerState
    ) {
        if char == "\"", state.field.trimmingCharacters(in: .whitespaces).isEmpty {
            state.field = ""
            state.inQuotes = true
            state.hasContent = true
        } else if char == delimiter {
            state.fields.append(state.field)
            state.field = ""
            state.hasContent = true
        } else if char == "\n" {
            state.finishRecordIfNeeded()
            state.lineNumber += 1
            state.recordStartLine = state.lineNumber
        } else {
            state.field.append(char)
            if !char.isWhitespace {
                state.hasContent = true
            }
        }
    }
}

private struct TokenizerState {
    var records: [FitatuCSVRecord] = []
    var fields: [String] = []
    var field = ""
    var inQuotes = false
    var hasContent = false
    var lineNumber = 1
    var recordStartLine = 1

    mutating func finishRecordIfNeeded() {
        guard hasContent || !fields.isEmpty else {
            field = ""
            return
        }
        fields.append(field)
        let isBlankSingleField = fields.count == 1
            && fields[0].trimmingCharacters(in: .whitespaces).isEmpty
        if !isBlankSingleField {
            records.append(FitatuCSVRecord(lineNumber: recordStartLine, fields: fields))
        }
        fields = []
        field = ""
        hasContent = false
    }
}

struct FitatuColumnMap {
    let columnCount: Int
    let dateIndex: Int
    let caloriesIndex: Int
    let proteinIndex: Int
    let carbsIndex: Int
    let fatIndex: Int
    let targetCaloriesIndex: Int?
    let targetProteinIndex: Int?
    let granularity: FitatuCSVGranularity

    private static let dateAliases: Set<String> = [
        "date", "day", "data", "dzien", "log_date", "entry_date", "datetime", "timestamp",
    ]
    private static let caloriesAliases: Set<String> = [
        "kcal", "calories", "calories_kcal", "calorie", "energy", "energy_kcal",
        "kalorie", "kaloria", "energia", "wartosc_energetyczna",
    ]
    private static let proteinAliases: Set<String> = [
        "protein", "proteins", "protein_g", "bialko", "bialko_g", "bialka",
    ]
    private static let carbsAliases: Set<String> = [
        "carbs", "carb", "carbohydrates", "carbohydrate", "carbs_g", "carbohydrates_g",
        "weglowodany", "weglowodany_g", "wegle",
    ]
    private static let fatAliases: Set<String> = [
        "fat", "fats", "fat_g", "fats_g", "tluszcz", "tluszcze", "tluszcz_g", "tluszcze_g",
    ]
    private static let targetCaloriesAliases: Set<String> = [
        "target_kcal", "target_calories", "target_calories_kcal", "calorie_goal",
        "calories_goal", "cel_kalorii", "cel_kcal",
    ]
    private static let targetProteinAliases: Set<String> = [
        "target_protein", "target_protein_g", "protein_goal", "cel_bialka", "cel_bialko",
    ]
    private static let itemizedMarkers: Set<String> = [
        "meal", "meal_type", "meal_name", "posilek", "product", "product_name",
        "item", "food", "food_name", "name", "produkt", "nazwa", "danie", "potrawa",
    ]

    static func matchedRequiredCount(in headers: [String]) -> Int {
        let normalized = headers.map(normalizeHeader)
        let sets = [dateAliases, caloriesAliases, proteinAliases, carbsAliases, fatAliases]
        return sets.filter { aliases in
            normalized.contains { aliases.contains($0) }
        }.count
    }

    static func resolve(from headers: [String]) throws -> Self {
        let normalized = headers.map(normalizeHeader)
        let dateIndex = firstIndex(in: normalized, matching: dateAliases)
        let caloriesIndex = firstIndex(in: normalized, matching: caloriesAliases)
        let proteinIndex = firstIndex(in: normalized, matching: proteinAliases)
        let carbsIndex = firstIndex(in: normalized, matching: carbsAliases)
        let fatIndex = firstIndex(in: normalized, matching: fatAliases)

        let requiredColumns: [(String, Int?)] = [
            ("date", dateIndex),
            ("calories", caloriesIndex),
            ("protein", proteinIndex),
            ("carbs", carbsIndex),
            ("fat", fatIndex),
        ]
        let missing: [String] = requiredColumns.compactMap { name, index in
            index == nil ? name : nil
        }

        guard
            missing.isEmpty,
            let dateIndex,
            let caloriesIndex,
            let proteinIndex,
            let carbsIndex,
            let fatIndex
        else {
            throw FitatuCSVParserError.missingRequiredColumns(missing)
        }

        let isItemized = normalized.contains { itemizedMarkers.contains($0) }
        return Self(
            columnCount: headers.count,
            dateIndex: dateIndex,
            caloriesIndex: caloriesIndex,
            proteinIndex: proteinIndex,
            carbsIndex: carbsIndex,
            fatIndex: fatIndex,
            targetCaloriesIndex: firstIndex(in: normalized, matching: targetCaloriesAliases),
            targetProteinIndex: firstIndex(in: normalized, matching: targetProteinAliases),
            granularity: isItemized ? .itemizedMeals : .dailySummary
        )
    }

    private static func firstIndex(in headers: [String], matching aliases: Set<String>) -> Int? {
        headers.firstIndex { aliases.contains($0) }
    }

    private static func normalizeHeader(_ raw: String) -> String {
        let folded = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .replacingOccurrences(of: "ł", with: "l")
        let withoutUnits = folded
            .replacingOccurrences(of: #"\([^)]*\)"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\[[^\]]*\]"#, with: " ", options: .regularExpression)
        return withoutUnits
            .replacingOccurrences(of: #"[\s/\-]+"#, with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }
}
