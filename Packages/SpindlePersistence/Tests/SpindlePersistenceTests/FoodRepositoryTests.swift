import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

private let noon = Date(timeIntervalSince1970: 1_800_000_000)

private func food(
    id: UUID = UUID(), _ name: String, kcal: Double = 100, barcodes: Set<String> = []
) throws -> Food {
    try Food(
        id: id,
        name: name,
        barcodes: barcodes,
        factsPer100: FoodFacts(energyKcal: kcal, proteinGrams: 1, carbsGrams: 2, fatGrams: 3),
        portions: [FoodPortion(name: "Pack", amount: 150)],
        origin: .manual
    )
}

@Test("AC-1 and AC-3 entries survive food edits, deletion and reopening")
func entriesKeepTheirNumbers() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        if FileManager.default.fileExists(atPath: directory.path) {
            do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
        }
    }
    let file = directory.appending(path: "food.json")
    let repository = FoodRepository(file: file)
    let original = try food("Skyr")
    let entry = try FoodEntry(food: original, amount: 150, loggedAt: noon)
    try await repository.save(original)
    try await repository.save(entry)
    let edited = try food(id: original.id, "Skyr", kcal: 90)
    try await repository.save(edited)
    #expect(try await repository.foods() == [edited])

    let reopened = FoodRepository(file: file)
    let day = DateInterval(start: noon, duration: 60)
    #expect(try await reopened.entries(in: day) == [entry])
    try await reopened.deleteFood(id: original.id)
    #expect(try await reopened.foods().isEmpty)
    #expect(try await reopened.entries(in: day).first?.facts.energyKcal == 150)
}

@Test("AC-3 an entry can be corrected and deleted")
func entryCorrection() async throws {
    let repository = FoodRepository(file: nil)
    let item = try food("Bread")
    let entry = try FoodEntry(food: item, amount: 50, loggedAt: noon)
    let corrected = try FoodEntry(id: entry.id, food: item, amount: 80, loggedAt: noon)
    let day = DateInterval(start: noon, duration: 60)
    try await repository.save(entry)
    try await repository.save(corrected)
    #expect(try await repository.entries(in: day) == [corrected])
    try await repository.deleteEntry(id: entry.id)
    try await repository.deleteEntry(id: entry.id)
    #expect(try await repository.entries(in: day).isEmpty)
}

@Test("A day's entries are in order and exclude the next midnight")
func entriesForOneDay() async throws {
    let repository = FoodRepository(file: nil)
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
    let repository = FoodRepository(file: nil)
    let first = try food("Old", barcodes: ["111", "222"])
    let second = try food("New", barcodes: ["222"])
    try await repository.save(first)
    #expect(try await repository.food(barcode: "222") == first)
    try await repository.save(second)
    #expect(try await repository.food(barcode: "222") == second)
    let kept = try await repository.food(barcode: "111")
    #expect(kept?.id == first.id)
    #expect(kept?.portions == first.portions)
    #expect(try await repository.food(barcode: "333") == nil)
    #expect(try await repository.foods().map(\.name) == ["New", "Old"])
}
