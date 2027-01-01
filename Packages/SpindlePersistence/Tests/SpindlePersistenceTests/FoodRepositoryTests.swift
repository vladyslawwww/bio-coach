import Foundation
import SpindleDomain
import SwiftData
import Testing

// WHITEBOX: Replaces the save step to prove a failed write changes nothing.
@testable import SpindlePersistence

private let noon = Date(timeIntervalSince1970: 1_800_000_000)

private func food(
    id: UUID = UUID(), _ name: String, kcal: Double = 100, barcodes: Set<String> = []
) throws -> Food {
    try Food(
        id: id,
        name: name,
        barcodes: barcodes,
        facts: FoodFacts(energyKcal: kcal, proteinGrams: 1, carbsGrams: 2, fatGrams: 3),
        portions: [FoodPortion(name: "Pack", amount: 150)],
        origin: .manual
    )
}

private func memoryRepository() throws -> FoodRepository {
    try FoodRepository(modelContainer: SpindleDatabase.makeDefaultContainer(inMemoryOnly: true))
}

private func withStore(_ body: (URL) async throws -> Void) async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { do { try FileManager.default.removeItem(at: folder) } catch { Issue.record(error) } }
    try await body(folder.appending(path: "default.store"))
}

private func open(_ store: URL) throws -> FoodRepository {
    try FoodRepository(modelContainer: SpindleDatabase.makeFileContainer(at: store))
}

private struct DiskFull: Error {}

@Test("AC-1 and AC-3 entries survive food edits, deletion and reopening")
func entriesKeepTheirNumbers() async throws {
    try await withStore { store in
        let repository = try open(store)
        let original = try food("Skyr")
        let entry = try FoodEntry(food: original, amount: 150, loggedAt: noon)
        try await repository.save(original)
        try await repository.save(entry)
        let edited = try food(id: original.id, "Skyr", kcal: 90)
        try await repository.save(edited)
        #expect(try await repository.foods() == [edited])

        let reopened = try open(store)
        let day = DateInterval(start: noon, duration: 60)
        #expect(try await reopened.entries(in: day) == [entry])
        try await reopened.deleteFood(id: original.id)
        #expect(try await reopened.foods().isEmpty)
        #expect(try await reopened.entries(in: day).first?.facts.energyKcal == 150)
    }
}

@Test("Saves from two parts of the app at once are all kept")
func concurrentWriters() async throws {
    try await withStore { store in
        let item = try food("Bread")
        let container = try SpindleDatabase.makeFileContainer(at: store)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0 ..< 40 {
                group.addTask {
                    let writer = FoodRepository(modelContainer: container)
                    try await writer.save(food("Food \(index)"))
                    try await writer.save(FoodEntry(food: item, amount: 10, loggedAt: noon))
                }
            }
            try await group.waitForAll()
        }
        let reopened = try open(store)
        #expect(try await reopened.foods().count == 40)
        #expect(try await reopened.entries(in: DateInterval(start: noon, duration: 1)).count == 40)
    }
}

@Test("An entry moved across New Year is there once, and deleting it leaves nothing")
func entryChangesDate() async throws {
    try await withStore { store in
        let repository = try open(store)
        let item = try food("Bread")
        let newYear = Date(timeIntervalSince1970: 1_798_761_600)
        let entry = try FoodEntry(food: item, amount: 50, loggedAt: newYear.addingTimeInterval(-1))
        let moved = try FoodEntry(id: entry.id, food: item, amount: 80, loggedAt: newYear)
        try await repository.save(entry)
        try await repository.save(moved)
        let both = DateInterval(start: newYear.addingTimeInterval(-86400), duration: 2 * 86400)
        #expect(try await open(store).entries(in: both) == [moved])
        try await repository.deleteEntry(id: entry.id)
        #expect(try await open(store).entries(in: both).isEmpty)
    }
}

@Test("A save that fails leaves everything as it was")
func failedSave() async throws {
    try await withStore { store in
        let repository = try open(store)
        let owner = try food("Bread", barcodes: ["111"])
        let entry = try FoodEntry(food: owner, amount: 50, loggedAt: noon)
        try await repository.save(owner)
        try await repository.save(entry)
        await repository.setSaveOperation { _ in throw DiskFull() }
        let moved = try FoodEntry(
            id: entry.id,
            food: owner,
            amount: 80,
            loggedAt: noon.addingTimeInterval(60)
        )
        await #expect(throws: DiskFull.self) { try await repository.save(moved) }
        await #expect(throws: DiskFull.self) { try await repository.save(food("Thief", barcodes: ["111"])) }
        await #expect(throws: DiskFull.self) { try await repository.deleteEntry(id: entry.id) }
        await #expect(throws: DiskFull.self) { try await repository.deleteFood(id: owner.id) }
        let hour = DateInterval(start: noon, duration: 3600)
        for reader in try [repository, open(store)] {
            #expect(try await reader.foods() == [owner])
            #expect(try await reader.entries(in: hour) == [entry])
        }
    }
}

@Test("Logging and showing a day stay fast after 3,000 entries")
func longHistory() async throws {
    try await withStore { store in
        let container = try SpindleDatabase.makeFileContainer(at: store)
        let item = try food("Bread")
        let context = ModelContext(container)
        for index in 0 ..< 3000 {
            let entry = try FoodEntry(
                food: item,
                amount: 10,
                loggedAt: noon.addingTimeInterval(Double(index) * 3600)
            )
            try context.insert(FoodEntryEntity(
                id: entry.id, loggedAt: entry.loggedAt, payload: JSONEncoder().encode(entry)
            ))
        }
        try context.save()
        let repository = FoodRepository(modelContainer: container)
        let elapsed = try await ContinuousClock().measure {
            try await repository.save(FoodEntry(food: item, amount: 10, loggedAt: noon))
            let day = DateInterval(start: noon, duration: 86400)
            #expect(try await repository.entries(in: day).count == 25)
        }
        #expect(elapsed < .milliseconds(100))
    }
}

@Test("AC-3 an entry can be corrected and deleted")
func entryCorrection() async throws {
    let repository = try memoryRepository()
    let item = try food("Bread")
    let entry = try FoodEntry(food: item, amount: 50, loggedAt: noon)
    let corrected = try FoodEntry(id: entry.id, food: item, amount: 80, loggedAt: noon)
    let day = DateInterval(start: noon, duration: 60)
    try await repository.save(entry)
    try await repository.save(corrected)
    #expect(try await repository.entries(in: day) == [corrected])
    try await repository.deleteEntry(id: corrected.id)
    try await repository.deleteEntry(id: corrected.id)
    #expect(try await repository.entries(in: day).isEmpty)
}

@Test("A day's entries are in order and exclude the next midnight")
func entriesForOneDay() async throws {
    let repository = try memoryRepository()
    let item = try food("Bread")
    for offset in [-1.0, 3600, 0, 86400] {
        let entry = try FoodEntry(food: item, amount: 10, loggedAt: noon.addingTimeInterval(offset))
        try await repository.save(entry)
    }
    let day = DateInterval(start: noon, duration: 86400)
    #expect(try await repository.entries(in: day).map(\.loggedAt) == [noon, noon.addingTimeInterval(3600)])
}

@Test("A barcode finds one food and moves when another food takes it")
func barcodeBelongsToOneFood() async throws {
    let repository = try memoryRepository()
    let first = try food("Old", barcodes: ["111", "222"])
    let second = try food("New", barcodes: ["222"])
    try await repository.save(first)
    #expect(try await repository.food(barcode: "222") == first)
    try await repository.save(second)
    #expect(try await repository.food(barcode: "222") == second)
    let kept = try await repository.food(barcode: "111")
    #expect(kept?.id == first.id)
    #expect(kept?.portions == first.portions)
    #expect(kept?.barcodes == ["111"])
    #expect(try await repository.food(barcode: "333") == nil)
    #expect(try await repository.foods().map(\.name) == ["New", "Old"])
}

@Test("A phone that had only health days keeps them when food arrives")
func databaseGainsFood() async throws {
    try await withStore { store in
        let day = DailyHealthSnapshot(id: "2027-01-15", day: noon, steps: 4000, activeEnergyKcal: 200)
        let before = Schema([HealthSnapshotEntity.self])
        let old = try ModelContainer(
            for: before,
            configurations: [ModelConfiguration(schema: before, url: store, cloudKitDatabase: .none)]
        )
        try await SwiftDataHealthSnapshotRepository(modelContainer: old).upsert(day)

        let container = try SpindleDatabase.makeFileContainer(at: store)
        try await FoodRepository(modelContainer: container).save(food("Bread"))
        #expect(try await SwiftDataHealthSnapshotRepository(modelContainer: container).fetchAll() == [day])
    }
}

@Test("Importing twice replaces the day, skips days logged here, and can be undone")
func importAndUndo() async throws {
    let repository = try memoryRepository()
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let bread = try food("Bread")
    let milk = try food("Milk")
    func imported(_ item: Food, _ amount: Double, day: Double) throws -> FoodEntry {
        try FoodEntry(
            food: item, amount: amount, loggedAt: noon.addingTimeInterval(day * 86400), source: .fitatuImport
        )
    }
    let own = try FoodEntry(food: bread, amount: 30, loggedAt: noon.addingTimeInterval(86400 + 3600))
    try await repository.save(own)
    let all = DateInterval(start: noon.addingTimeInterval(-86400), duration: 5 * 86400)

    let first = try [imported(bread, 10, day: 0), imported(milk, 20, day: 1)]
    let receipt = try await repository.importHistory(first, foods: [bread, milk], calendar: calendar)
    #expect(receipt.added == [first[0]])
    #expect(receipt.skippedDays == 1)
    #expect(try await repository.entries(in: all) == [first[0], own])
    #expect(try await repository.foods() == [bread], "Milk was only on the day left alone")

    let second = try [imported(milk, 40, day: 0)]
    let again = try await repository.importHistory(second, foods: [milk], calendar: calendar)
    #expect(try await repository.entries(in: all) == [second[0], own])
    try await repository.undo(again)
    #expect(try await repository.entries(in: all) == [first[0], own])
    #expect(try await repository.foods() == [bread])
    try await repository.undo(receipt)
    #expect(try await repository.entries(in: all) == [own])
    #expect(try await repository.foods() == [bread], "Food logged since still uses it")
}
