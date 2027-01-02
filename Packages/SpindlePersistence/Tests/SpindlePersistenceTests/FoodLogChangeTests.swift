import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Suite("Changing the food log and taking it back")
struct FoodLogChangeTests {
    private let noon = Date(timeIntervalSince1970: 1_800_000_000)
    private let repository: FoodRepository

    init() throws {
        repository = try FoodRepository.inMemory()
    }

    private struct State: Equatable {
        let foods: [Food]
        let entries: [FoodEntry]
    }

    private func state() async throws -> State {
        try await State(
            foods: repository.foods(),
            entries: repository.entries(in: DateInterval(start: .distantPast, end: .distantFuture))
        )
    }

    private func food(_ name: String, id: UUID = UUID(), barcodes: Set<String> = []) throws -> Food {
        try Food(
            id: id,
            name: name,
            barcodes: barcodes,
            facts: FoodFacts(energyKcal: 100, proteinGrams: 1, carbsGrams: 2, fatGrams: 3),
            origin: .manual
        )
    }

    private func entry(_ food: Food, _ amount: Double = 100) throws -> FoodEntry {
        try FoodEntry(food: food, amount: amount, loggedAt: noon)
    }

    @Test("Logging a meal is undone whole, and its new foods are forgotten")
    func undoMeal() async throws {
        let bread = try food("Bread")
        try await repository.save(bread)
        let before = try await state()
        let milk = try food("Milk")
        let change = try await repository.log([entry(bread), entry(milk)], of: [bread, milk])
        #expect(try await state().entries.count == 2)
        #expect(try await repository.undo(change))
        #expect(try await state() == before)
    }

    @Test("A correction and a deletion are undone exactly")
    func undoCorrectionAndDeletion() async throws {
        let bread = try food("Bread")
        let first = try entry(bread)
        try await repository.log([first], of: [bread])
        let before = try await state()
        let corrected = try first.changing(amount: 40, loggedAt: noon.addingTimeInterval(-86400))
        let correction = try await repository.log([corrected])
        #expect(try await state().entries == [corrected])
        #expect(try await repository.undo(correction))
        #expect(try await state() == before)

        let deletion = try await repository.deleteEntry(id: first.id)
        #expect(try await state().entries.isEmpty)
        #expect(try await repository.undo(deletion))
        #expect(try await state() == before)
    }

    /// Repeated because the order in which foods are restored is random.
    @Test("Undo gives a moved barcode back to the food that had it", arguments: 1 ... 20)
    func movedBarcode(run: Int) async throws {
        try await repository.save(food("Skyr", barcodes: ["222"]))
        let other = try food("Other")
        try await repository.save(other)
        let before = try await state()
        let change = try await repository.save(food("Other", id: other.id, barcodes: ["222"]))
        #expect(try await repository.undo(change))
        #expect(try await state() == before, "Run \(run)")
    }

    @Test("Undo refuses after a later edit and changes nothing")
    func laterEdit() async throws {
        let bread = try food("Bread")
        let (first, second) = try (entry(bread), entry(bread, 20))
        let change = try await repository.log([first, second], of: [bread])
        try await repository.log([first.changing(amount: 40, loggedAt: noon)])
        let edited = try await state()
        #expect(try await !repository.undo(change))
        #expect(try await state() == edited)
    }

    @Test("A food used by a later entry, or edited since, stays")
    func keepsUsedFoods() async throws {
        let (bread, milk) = try (food("Bread"), food("Milk"))
        let change = try await repository.log([entry(bread), entry(milk)], of: [bread, milk])
        let later = try entry(bread, 10)
        try await repository.log([later])
        let edited = try Food(id: milk.id, name: "Oat milk", facts: milk.facts, origin: .manual)
        try await repository.save(edited)
        #expect(try await repository.undo(change))
        #expect(try await state() == State(foods: [bread, edited], entries: [later]))
    }

    @Test("A barcode that moved to a new food goes back to its old one")
    func barcodeGoesBack() async throws {
        let skyr = try food("Skyr", barcodes: ["111", "222"])
        try await repository.save(skyr)
        let other = try food("Skyr 450 g", barcodes: ["222"])
        let change = try await repository.log([entry(other)], of: [other])
        #expect(try await repository.food(barcode: "222") == other)
        #expect(try await repository.undo(change))
        #expect(try await state() == State(foods: [skyr], entries: []))
    }

    @Test("A barcode stays with a new food that is still used")
    func barcodeStays() async throws {
        let skyr = try food("Skyr", barcodes: ["222"])
        try await repository.save(skyr)
        let other = try food("Skyr 450 g", barcodes: ["222"])
        let change = try await repository.log([entry(other)], of: [other])
        try await repository.log([entry(other, 5)])
        #expect(try await repository.undo(change))
        #expect(try await repository.foods().filter { $0.barcodes.contains("222") } == [other])
    }

    @Test("A deleted food comes back with its barcodes, and its entries never left")
    func undoDeletedFood() async throws {
        let skyr = try food("Skyr", barcodes: ["111"])
        try await repository.log([entry(skyr)], of: [skyr])
        let before = try await state()
        let change = try await repository.deleteFood(id: skyr.id)
        #expect(!change.isEmpty)
        #expect(try await repository.deleteFood(id: skyr.id).isEmpty)
        #expect(try await state() == State(foods: [], entries: before.entries))
        #expect(try await repository.undo(change))
        #expect(try await state() == before)
    }

    @Test("Undoing a food-only change refuses when the food changed again since")
    func laterFoodOnlyEdit() async throws {
        let skyr = try food("Skyr")
        try await repository.save(skyr)
        let deletion = try await repository.deleteFood(id: skyr.id)
        let recreated = try food("Skyr new", id: skyr.id)
        try await repository.save(recreated)
        let after = try await state()
        #expect(try await !repository.undo(deletion))
        #expect(try await state() == after)
    }

    @Test("A change survives being saved with a chat message") func codable() async throws {
        let bread = try food("Bread", barcodes: ["111"])
        let change = try await repository.log([entry(bread)], of: [bread])
        let data = try JSONEncoder().encode(change)
        let decoded = try JSONDecoder().decode(FoodLogChange.self, from: data)
        #expect(decoded == change)
        #expect(try await repository.undo(decoded))
        #expect(try await state() == State(foods: [], entries: []))
    }

    @Test("A dish can be created, updated in place, renamed, deleted and undone at every step")
    func dishLifecycleAndNoOpSave() async throws {
        let rice = try food("Rice")
        let dish = try Food(cooking: "Stew", from: [entry(rice, 200)], cookedWeightGrams: 400)
        let created = try await repository.save(dish)
        #expect(!created.isEmpty)
        #expect(try await repository.save(dish).isEmpty)

        let updated = try Food(id: dish.id, cooking: "Stew", from: [entry(rice, 200)], cookedWeightGrams: 300)
        let edited = try await repository.save(updated)
        #expect(!edited.isEmpty)
        #expect(try await repository.foods() == [updated])
        #expect(try await repository.undo(edited))
        #expect(try await repository.foods() == [dish])

        let renamed = try Food(id: dish.id, name: "Lunch stew", facts: dish.facts, origin: .cooked)
        let renameChange = try await repository.save(renamed)
        #expect(try await repository.foods() == [renamed])
        let deleted = try await repository.deleteFood(id: dish.id)
        #expect(try await repository.foods().isEmpty)
        #expect(try await repository.undo(deleted))
        #expect(try await repository.foods() == [renamed])
        #expect(try await repository.undo(renameChange))
        #expect(try await repository.foods() == [dish])
        #expect(try await repository.undo(created))
        #expect(try await repository.foods().isEmpty)
    }
}
