public import Foundation
public import SpindleDomain

public enum FitatuExportError: Error, Equatable, Sendable {
    /// Not a Fitatu export, or the file is damaged.
    case unreadable
}

/// Everything eaten in one Fitatu export (`.xls`), with each item's own numbers.
public struct FitatuExport: Equatable, Sendable {
    public private(set) var foods: [Food]
    public private(set) var entries: [FoodEntry]
    /// Items left out because their date, amount or main numbers could not be read.
    public private(set) var skippedItems: Int

    /// Foods already on this device keep their identity, so importing twice does not duplicate them.
    public init(workbook data: Data, known: [Food], calendar: Calendar) throws {
        let rows: [[Int: String]]
        do {
            rows = try ExcelWorkbookReader.rows(in: data)
        } catch is ExcelWorkbookError {
            throw FitatuExportError.unreadable
        }
        guard
            let header = rows.firstIndex(where: { $0.values.contains(FitatuRowReader.itemColumn) }),
            let reader = FitatuRowReader(header: rows[header])
        else { throw FitatuExportError.unreadable }

        var collector = FitatuFoodCollector(known: known)
        var entries: [FoodEntry] = []
        var skipped = 0
        var clock = FitatuMealClock(calendar: calendar)
        for row in rows[(header + 1)...] {
            clock.read(date: reader.text(.date, in: row), meal: reader.text(.meal, in: row))
            guard !reader.text(.item, in: row).isEmpty else { continue }
            do {
                guard let loggedAt = clock.next(), let item = try reader.item(in: row) else {
                    skipped += 1
                    continue
                }
                try entries.append(FoodEntry(
                    food: item.food(id: collector.id(for: item)),
                    amount: item.amount,
                    loggedAt: loggedAt,
                    source: .fitatuImport,
                    diaryDay: clock.diaryDay
                ))
            } catch is DomainValidationError {
                skipped += 1
            }
        }
        foods = try collector.newFoods()
        self.entries = entries
        skippedItems = skipped
    }

    private init() {
        foods = []
        entries = []
        skippedItems = 0
    }

    public static let empty = Self()

    /// Adds another file. A day in both counts once, from the file with more of it, because an export made
    /// at noon lacks that day's dinner.
    public mutating func append(_ other: Self) {
        let here = Dictionary(grouping: entries, by: \.diaryDay)
        let there = Dictionary(grouping: other.entries, by: \.diaryDay)
        let fuller = there.filter { $0.value.count >= here[$0.key, default: []].count }
        entries.removeAll { fuller[$0.diaryDay] != nil }
        entries += other.entries.filter { fuller[$0.diaryDay] != nil }
        foods += other.foods
        skippedItems += other.skippedItems
    }
}

/// Gives every item with the same name and unit one food.
private struct FitatuFoodCollector {
    private struct Key: Hashable {
        let name: String
        let unit: FoodUnit
    }

    private let known: [Key: UUID]
    private var added: [(id: UUID, item: FitatuItem)] = []
    private var positions: [Key: Int] = [:]

    init(known foods: [Food]) {
        known = Dictionary(
            foods.map { (Key(name: $0.name, unit: $0.unit), $0.id) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    mutating func id(for item: FitatuItem) -> UUID {
        let key = Key(name: item.name, unit: item.unit)
        if let id = known[key] {
            return id
        }
        guard let position = positions[key] else {
            positions[key] = added.count
            added.append((UUID(), item))
            return added[added.count - 1].id
        }
        // The biggest portion loses the least to rounding.
        if item.amount > added[position].item.amount {
            added[position].item = item
        }
        return added[position].id
    }

    func newFoods() throws -> [Food] {
        try added.map { try $0.item.food(id: $0.id) }
    }
}
