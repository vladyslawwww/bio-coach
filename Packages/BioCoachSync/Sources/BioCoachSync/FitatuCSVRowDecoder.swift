import Foundation

struct FitatuParsedRow {
    let dayId: String
    let day: Date
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let targetCalories: Int?
    let targetProtein: Double?
}

struct FitatuDayAccumulator {
    let id: String
    let day: Date
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var targetCalories: Int?
    var targetProtein: Double?
    var rowCount: Int

    init(row: FitatuParsedRow) {
        id = row.dayId
        day = row.day
        calories = row.calories
        protein = row.protein
        carbs = row.carbs
        fat = row.fat
        targetCalories = row.targetCalories
        targetProtein = row.targetProtein
        rowCount = 1
    }

    mutating func add(_ row: FitatuParsedRow) {
        calories += row.calories
        protein += row.protein
        carbs += row.carbs
        fat += row.fat
        targetCalories = row.targetCalories ?? targetCalories
        targetProtein = row.targetProtein ?? targetProtein
        rowCount += 1
    }
}

enum FitatuCSVRowDecoder {
    static func decode(
        _ record: FitatuCSVRecord,
        columns: FitatuColumnMap
    ) -> Result<FitatuParsedRow, FitatuCSVRejectionReason> {
        guard record.fields.count == columns.columnCount else {
            return .failure(.wrongColumnCount(expected: columns.columnCount, actual: record.fields.count))
        }

        let rawDate = record.fields[columns.dateIndex]
        guard let parsedDate = FitatuCSVDateParser.parse(rawDate) else {
            return .failure(.invalidDate(rawDate.trimmingCharacters(in: .whitespacesAndNewlines)))
        }

        return decodeMacros(record.fields, columns: columns).flatMap { macros in
            decodeTargets(record.fields, columns: columns).map { targets in
                FitatuParsedRow(
                    dayId: parsedDate.id,
                    day: parsedDate.day,
                    calories: macros[0],
                    protein: macros[1],
                    carbs: macros[2],
                    fat: macros[3],
                    targetCalories: targets.calories,
                    targetProtein: targets.protein
                )
            }
        }
    }

    static func roundMacro(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    private static func decodeMacros(
        _ fields: [String],
        columns: FitatuColumnMap
    ) -> Result<[Double], FitatuCSVRejectionReason> {
        let entries: [(String, Int)] = [
            ("calories", columns.caloriesIndex),
            ("protein", columns.proteinIndex),
            ("carbs", columns.carbsIndex),
            ("fat", columns.fatIndex),
        ]
        return entries.reduce(.success([])) { partial, entry in
            partial.flatMap { collected in
                FitatuCSVNumberParser.parseNonNegative(fields[entry.1], fieldName: entry.0)
                    .map { collected + [$0] }
            }
        }
    }

    private static func decodeTargets(
        _ fields: [String],
        columns: FitatuColumnMap
    ) -> Result<(calories: Int?, protein: Double?), FitatuCSVRejectionReason> {
        let calResult: Result<Int?, FitatuCSVRejectionReason> = columns.targetCaloriesIndex.map { idx in
            FitatuCSVNumberParser.parsePositiveOptional(fields[idx], fieldName: "targetCalories")
                .map { $0.map { Int($0.rounded()) } }
        } ?? .success(nil)

        let proteinResult: Result<Double?, FitatuCSVRejectionReason> = columns.targetProteinIndex.map { idx in
            FitatuCSVNumberParser.parsePositiveOptional(fields[idx], fieldName: "targetProtein")
                .map { $0.map(roundMacro) }
        } ?? .success(nil)

        return calResult.flatMap { calories in
            proteinResult.map { protein in (calories, protein) }
        }
    }
}
