import BioCoachDomain
public import Foundation

/// Standalone parser for documented Fitatu CSV nutrition exports (English and Polish headers).
/// Supports daily summaries and itemized meal rows, comma/semicolon/tab delimiters,
/// UTF-8 BOM, RFC 4180 quotes, dot and comma decimals, and ISO or European date formats.
public struct FitatuCSVParser: Sendable {
    public let defaultTargetCaloriesKcal: Int
    public let defaultTargetProteinGrams: Double

    public init(
        defaultTargetCaloriesKcal: Int = 2200,
        defaultTargetProteinGrams: Double = 150
    ) {
        self.defaultTargetCaloriesKcal = max(1, defaultTargetCaloriesKcal)
        self.defaultTargetProteinGrams = max(1, defaultTargetProteinGrams)
    }

    public func parse(data: Data) throws -> FitatuCSVImportResult {
        guard let text = String(data: data, encoding: .utf8) else {
            throw FitatuCSVParserError.unreadableEncoding
        }
        return try parse(text)
    }

    public func parse(_ csvText: String) throws -> FitatuCSVImportResult {
        let cleaned = stripBOMAndNormalizeLineEndings(csvText)
        guard let headerLine = firstNonEmptyLine(in: cleaned) else {
            throw FitatuCSVParserError.emptyFile
        }

        let delimiter = detectDelimiter(forHeaderLine: headerLine)
        let records = FitatuCSVTokenizer.tokenize(cleaned, delimiter: delimiter)
        guard let headerRecord = records.first else {
            throw FitatuCSVParserError.emptyFile
        }

        let columns = try FitatuColumnMap.resolve(from: headerRecord.fields)
        var accumulators: [String: FitatuDayAccumulator] = [:]
        var rejectedRows: [FitatuCSVRejectedRow] = []
        var deduplicatedDateCount = 0

        for record in records.dropFirst() {
            switch FitatuCSVRowDecoder.decode(record, columns: columns) {
            case let .success(row):
                apply(
                    row,
                    granularity: columns.granularity,
                    accumulators: &accumulators,
                    deduplicatedDateCount: &deduplicatedDateCount
                )
            case let .failure(reason):
                rejectedRows.append(FitatuCSVRejectedRow(lineNumber: record.lineNumber, reason: reason))
            }
        }

        let days = accumulators.keys.sorted()
            .compactMap { accumulators[$0] }
            .map(makeDailyNutrition)

        return FitatuCSVImportResult(
            days: days,
            rejectedRows: rejectedRows,
            granularity: columns.granularity,
            deduplicatedDateCount: deduplicatedDateCount
        )
    }

    private func apply(
        _ row: FitatuParsedRow,
        granularity: FitatuCSVGranularity,
        accumulators: inout [String: FitatuDayAccumulator],
        deduplicatedDateCount: inout Int
    ) {
        guard var existing = accumulators[row.dayId] else {
            accumulators[row.dayId] = FitatuDayAccumulator(row: row)
            return
        }
        if granularity == .itemizedMeals {
            existing.add(row)
            accumulators[row.dayId] = existing
        } else {
            deduplicatedDateCount += 1
            accumulators[row.dayId] = FitatuDayAccumulator(row: row)
        }
    }

    private func makeDailyNutrition(from acc: FitatuDayAccumulator) -> FitatuDailyNutrition {
        let nutrition = DailyNutrition(
            caloriesKcal: Int(acc.calories.rounded()),
            proteinGrams: FitatuCSVRowDecoder.roundMacro(acc.protein),
            carbsGrams: FitatuCSVRowDecoder.roundMacro(acc.carbs),
            fatGrams: FitatuCSVRowDecoder.roundMacro(acc.fat),
            targetCaloriesKcal: acc.targetCalories ?? defaultTargetCaloriesKcal,
            targetProteinGrams: acc.targetProtein ?? defaultTargetProteinGrams,
            source: .fitatuImport,
            hasImportedTargets: acc.targetCalories != nil && acc.targetProtein != nil
        )
        return FitatuDailyNutrition(
            id: acc.id,
            day: acc.day,
            nutrition: nutrition,
            rowCount: acc.rowCount
        )
    }

    private func stripBOMAndNormalizeLineEndings(_ text: String) -> String {
        let withoutBOM = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        return withoutBOM
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private func firstNonEmptyLine(in text: String) -> String? {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map(String.init)
    }

    private func detectDelimiter(forHeaderLine line: String) -> Character {
        let candidates: [Character] = [",", ";", "\t"]
        return candidates.max { lhs, rhs in
            delimiterScore(lhs, line: line) < delimiterScore(rhs, line: line)
        } ?? ","
    }

    private func delimiterScore(_ delimiter: Character, line: String) -> (Int, Int) {
        let fields = FitatuCSVTokenizer.tokenize(line, delimiter: delimiter).first?.fields ?? []
        return (FitatuColumnMap.matchedRequiredCount(in: fields), fields.count)
    }
}
