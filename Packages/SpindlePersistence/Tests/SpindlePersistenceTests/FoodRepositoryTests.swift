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
        facts: FoodFacts(energyKcal: kcal, proteinGrams: 1, carbsGrams: 2, fatGrams: 3),
        portions: [FoodPortion(name: "Pack", amount: 150)],
        origin: .manual
    )
}

private func withFolder(_ body: (URL) async throws -> Void) async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { do { try FileManager.default.removeItem(at: folder) } catch { Issue.record(error) } }
    try await body(folder)
}

@Test("AC-1 and AC-3 entries survive food edits, deletion and reopening")
func entriesKeepTheirNumbers() async throws {
    try await withFolder { folder in
        let repository = FoodRepository(folder: folder)
        let original = try food("Skyr")
        let entry = try FoodEntry(food: original, amount: 150, loggedAt: noon)
        try await repository.save(original)
        try await repository.save(entry)
        let edited = try food(id: original.id, "Skyr", kcal: 90)
        try await repository.save(edited)
        #expect(try await repository.foods() == [edited])

        let reopened = FoodRepository(folder: folder)
        let day = DateInterval(start: noon, duration: 60)
        #expect(try await reopened.entries(in: day) == [entry])
        try await reopened.deleteFood(id: original.id)
        #expect(try await reopened.foods().isEmpty)
        #expect(try await reopened.entries(in: day).first?.facts.energyKcal == 150)
    }
}

@Test("Saves from two parts of the app at once are all kept")
func concurrentWriters() async throws {
    try await withFolder { folder in
        let item = try food("Bread")
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0 ..< 40 {
                group.addTask {
                    let writer = FoodRepository(folder: folder)
                    try await writer.save(food("Food \(index)"))
                    try await writer.save(FoodEntry(food: item, amount: 10, loggedAt: noon))
                }
            }
            try await group.waitForAll()
        }
        let reopened = FoodRepository(folder: folder)
        #expect(try await reopened.foods().count == 40)
        #expect(try await reopened.entries(in: DateInterval(start: noon, duration: 1)).count == 40)
    }
}

@Test("A damaged file is reported and left as it was")
func damagedFile() async throws {
    try await withFolder { folder in
        let repository = FoodRepository(folder: folder)
        try await repository.save(food("Bread"))
        let file = folder.appending(path: "foods.json")
        let text = try String(contentsOf: file, encoding: .utf8)
        let broken = text.replacingOccurrences(of: "\"energyKcal\":100", with: "\"energyKcal\":-1")
        #expect(broken != text)
        try Data(broken.utf8).write(to: file)
        await #expect(throws: (any Error).self) { try await repository.save(food("Milk")) }
        #expect(try String(contentsOf: file, encoding: .utf8) == broken)
    }
}

@Test("An entry moved to another month is there once")
func entryChangesMonth() async throws {
    let repository = FoodRepository(folder: nil)
    let item = try food("Bread")
    let entry = try FoodEntry(food: item, amount: 50, loggedAt: noon)
    let earlier = noon.addingTimeInterval(-40 * 86400)
    let moved = try FoodEntry(id: entry.id, food: item, amount: 50, loggedAt: earlier)
    try await repository.save(entry)
    try await repository.replace(entry, with: moved)
    let all = DateInterval(start: noon.addingTimeInterval(-90 * 86400), duration: 180 * 86400)
    #expect(try await repository.entries(in: all) == [moved])
}

@Test("Logging and showing a day stay under 100 ms in a full month")
func busyMonth() async throws {
    try await withFolder { folder in
        let item = try food("Bread")
        let month = try (0 ..< 600).map {
            try FoodEntry(food: item, amount: 10, loggedAt: noon.addingTimeInterval(Double($0) * 60))
        }
        try JSONEncoder().encode(month).write(to: folder.appending(path: "entries-2027-01.json"))
        let repository = FoodRepository(folder: folder)
        let elapsed = try await ContinuousClock().measure {
            try await repository.save(FoodEntry(food: item, amount: 10, loggedAt: noon))
            let day = DateInterval(start: noon, duration: 600 * 60)
            #expect(try await repository.entries(in: day).count == 601)
        }
        #expect(elapsed < .milliseconds(100))
    }
}

@Test("AC-3 an entry can be corrected and deleted")
func entryCorrection() async throws {
    let repository = FoodRepository(folder: nil)
    let item = try food("Bread")
    let entry = try FoodEntry(food: item, amount: 50, loggedAt: noon)
    let corrected = try FoodEntry(id: entry.id, food: item, amount: 80, loggedAt: noon)
    let day = DateInterval(start: noon, duration: 60)
    try await repository.save(entry)
    try await repository.save(corrected)
    #expect(try await repository.entries(in: day) == [corrected])
    try await repository.delete(corrected)
    try await repository.delete(corrected)
    #expect(try await repository.entries(in: day).isEmpty)
}

@Test("A day's entries are in order and exclude the next midnight")
func entriesForOneDay() async throws {
    let repository = FoodRepository(folder: nil)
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
    let repository = FoodRepository(folder: nil)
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
