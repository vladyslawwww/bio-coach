import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Suite("Food brought over from another app")
struct FoodImportTests {
    private static let midnight = Date(timeIntervalSince1970: 1_799_971_200)
    private let repository: FoodRepository
    private let calendar: Calendar
    private let all = DateInterval(start: midnight.addingTimeInterval(-3 * 86400), duration: 9 * 86400)

    init() throws {
        repository = try FoodRepository(
            modelContainer: SpindleDatabase.makeDefaultContainer(inMemoryOnly: true)
        )
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        calendar = utc
    }

    private func food(_ name: String) throws -> Food {
        try Food(
            name: name,
            facts: FoodFacts(energyKcal: 100, proteinGrams: 1, carbsGrams: 2, fatGrams: 3),
            origin: .fitatuImport
        )
    }

    private func time(_ day: Int, hour: Double) -> Date {
        Self.midnight.addingTimeInterval(Double(day) * 86400 + hour * 3600)
    }

    private func imported(_ food: Food, _ amount: Double, day: Int, hour: Double = 8) throws -> FoodEntry {
        try FoodEntry(
            food: food,
            amount: amount,
            loggedAt: time(day, hour: hour),
            source: .fitatuImport,
            diaryDay: "day \(day)"
        )
    }

    @Test("Importing twice replaces the day, skips days logged here, and can be undone")
    func importAndUndo() async throws {
        let bread = try food("Bread")
        let milk = try food("Milk")
        let own = try FoodEntry(food: bread, amount: 30, loggedAt: time(1, hour: 9))
        try await repository.log([own])

        let first = try [imported(bread, 10, day: 0), imported(milk, 20, day: 1)]
        let receipt = try await repository.importHistory(first, foods: [bread, milk], calendar: calendar)
        #expect(receipt.added == [first[0]])
        #expect(receipt.skippedDays == 1)
        #expect(try await repository.entries(in: all) == [first[0], own])
        #expect(try await repository.foods() == [bread], "Milk was only on the day left alone")

        let second = try [imported(milk, 40, day: 0)]
        let again = try await repository.importHistory(second, foods: [milk], calendar: calendar)
        #expect(try await repository.entries(in: all) == [second[0], own])
        #expect(try await repository.undo(again) == 0)
        #expect(try await repository.entries(in: all) == [first[0], own])
        #expect(try await repository.foods() == [bread])
        #expect(try await repository.undo(receipt) == 0)
        #expect(try await repository.entries(in: all) == [own])
        #expect(try await repository.foods() == [bread], "Food logged since still uses it")
    }

    @Test("Undo keeps the days and foods corrected since, and takes back the rest")
    func undoKeepsCorrections() async throws {
        let foods = try ["Bread", "Milk", "Soup", "Rice"].map(food)
        let entries = try [
            imported(foods[0], 10, day: 0),
            imported(foods[1], 20, day: 0, hour: 12),
            imported(foods[2], 30, day: 1),
            imported(foods[3], 40, day: 2),
        ]
        let receipt = try await repository.importHistory(entries, foods: foods, calendar: calendar)
        let corrected = try FoodEntry(
            id: entries[0].id,
            food: foods[0],
            amount: 999,
            loggedAt: time(0, hour: 8)
        )
        try await repository.log([corrected])
        let renamed = try Food(
            id: foods[2].id,
            name: "Tomato soup",
            barcodes: ["111"],
            facts: foods[2].facts,
            origin: .manual
        )
        try await repository.save(renamed)
        try await repository.deleteEntry(id: entries[3].id)

        #expect(try await repository.undo(receipt) == 1)
        #expect(try await repository.entries(in: all) == [corrected, entries[1]])
        #expect(try await repository.foods() == [foods[0], foods[1], renamed])
    }

    @Test("A food already saved here is neither changed by an import nor deleted by its undo")
    func importKeepsSavedFoods() async throws {
        let older = try food("Bread")
        let saved = try Food(
            id: older.id,
            name: "My bread",
            barcodes: ["111"],
            facts: older.facts,
            origin: .manual
        )
        try await repository.save(saved)
        let receipt = try await repository.importHistory(
            [imported(older, 10, day: 0)], foods: [older], calendar: calendar
        )
        #expect(try await repository.foods() == [saved])
        #expect(try await repository.undo(receipt) == 0)
        #expect(try await repository.foods() == [saved])
    }

    @Test("Importing again after a correction leaves that day alone")
    func importKeepsCorrections() async throws {
        let bread = try food("Bread")
        let entry = try imported(bread, 10, day: 0)
        _ = try await repository.importHistory([entry], foods: [bread], calendar: calendar)
        let corrected = try FoodEntry(
            id: entry.id, food: bread, amount: 15, loggedAt: entry.loggedAt, source: .fitatuImport
        )
        try await repository.log([corrected])
        let receipt = try await repository.importHistory(
            [imported(bread, 10, day: 0)], foods: [], calendar: calendar
        )
        #expect(receipt.skippedDays == 1)
        #expect(try await repository.entries(in: all) == [corrected])
    }

    @Test("A day imported again in another time zone is replaced, and its neighbours stay", arguments: [
        "America/Los_Angeles", "Pacific/Kiritimati", "Pacific/Pago_Pago",
    ])
    func importsInAnotherTimeZone(name: String) async throws {
        let bread = try food("Bread")
        let before = try (0 ... 2).flatMap { day in
            try [8.0, 19].map { try imported(bread, 10, day: day, hour: $0) }
        }
        _ = try await repository.importHistory(before, foods: [bread], calendar: calendar)
        var away = calendar
        away.timeZone = try #require(TimeZone(identifier: name))
        let shift = Double(away.timeZone.secondsFromGMT(for: Self.midnight)) / 3600
        let after = try [8.0, 19].map { try imported(bread, 20, day: 1, hour: $0 - shift) }

        let receipt = try await repository.importHistory(after, foods: [], calendar: away)
        let neighbours = before.filter { $0.diaryDay != "day 1" }
        let kept = try await repository.entries(in: all)
        #expect(Set(kept.map(\.id)) == Set((neighbours + after).map(\.id)))
        #expect(try await repository.undo(receipt) == 0)
        #expect(try await repository.entries(in: all) == before)
    }
}
