public import Foundation
public import SpindleDomain
import SwiftData

/// What an import changed, so it can be taken back.
public struct FoodImportReceipt: Equatable, Sendable {
    struct Day: Equatable {
        let added: [FoodEntry]
        let replaced: [FoodEntry]
    }

    let days: [Day]
    let addedFoods: [Food]
    /// Days left alone because food was already logged or corrected in Spindle.
    public let skippedDays: Int

    public var added: [FoodEntry] {
        days.flatMap(\.added)
    }
}

public extension FoodRepository {
    /// Adds past days from another app. A day imported before is replaced, and a day with food logged or
    /// corrected in Spindle is left alone.
    func importHistory(
        _ entries: [FoodEntry],
        foods: [Food],
        calendar: Calendar
    ) throws -> FoodImportReceipt {
        var days: [FoodImportReceipt.Day] = []
        var addedFoods: [Food] = []
        var skippedDays = 0
        try commit {
            for (diaryDay, incoming) in Dictionary(grouping: entries, by: \.diaryDay) {
                let day = incoming.reduce(DateInterval(
                    start: incoming[0].loggedAt,
                    duration: 0
                )) { span, entry in
                    guard let day = calendar.dateInterval(of: .day, for: entry.loggedAt) else { return span }
                    return DateInterval(start: min(span.start, day.start), end: max(span.end, day.end))
                }
                guard try self.entries(in: day).allSatisfy({ $0.diaryDay != nil }) else {
                    skippedDays += 1
                    continue
                }
                // An earlier import in another time zone can have put this day's food up to a day away.
                let nearby = DateInterval(
                    start: day.start.addingTimeInterval(-86400), end: day.end.addingTimeInterval(86400)
                )
                let replaced = try self.entries(in: nearby)
                    .filter { $0.diaryDay != nil && $0.diaryDay == diaryDay }
                try replaced.forEach { try entryEntity($0.id).map(modelContext.delete) }
                try incoming.forEach(store)
                days.append(.init(added: incoming, replaced: replaced))
            }
            let used = Set(days.flatMap(\.added).map(\.foodID))
            addedFoods = try foods.filter { try used.contains($0.id) && entity($0.id) == nil }
            try addedFoods.forEach(saveMovingBarcodes)
        }
        return FoodImportReceipt(days: days, addedFoods: addedFoods, skippedDays: skippedDays)
    }

    /// Takes an import back, except for days and foods corrected since. A food it added also stays if
    /// something logged since uses it. Returns how many days stayed.
    func undo(_ receipt: FoodImportReceipt) throws -> Int {
        var keptDays = 0
        try commit {
            for day in receipt.days {
                guard try day.added.allSatisfy(isUnchanged) else {
                    keptDays += 1
                    continue
                }
                try day.added.forEach { try entryEntity($0.id).map(modelContext.delete) }
                try day.replaced.forEach(store)
            }
            let everything = DateInterval(start: .distantPast, end: .distantFuture)
            let used = try Set(entries(in: everything).map(\.foodID))
            for food in receipt.addedFoods where !used.contains(food.id) {
                guard let stored = try entity(food.id) else { continue }
                if try decoder.decode(Food.self, from: stored.payload) == food {
                    modelContext.delete(stored)
                }
            }
        }
        return keptDays
    }

    /// Deleting an entry does not count as a correction.
    private func isUnchanged(_ entry: FoodEntry) throws -> Bool {
        guard let stored = try entryEntity(entry.id) else { return true }
        return try decoder.decode(FoodEntry.self, from: stored.payload) == entry
    }
}
