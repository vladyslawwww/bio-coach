import Foundation
import SpindleDomain
import Testing

// WHITEBOX: a damaged table cannot be loaded through the app's own file
@testable import SpindleSync

@Suite("Reference foods")
struct ReferenceFoodsTests {
    @Test("The table in the app is whole and keeps unknown nutrients unknown") func wholeTable() throws {
        let foods = try ReferenceFoods().foods
        #expect(foods.count > 3000)
        #expect(Set(foods.map(\.id)).count == foods.count)
        let egg = try #require(foods.first { $0.name == "Egg, raw" })
        #expect(egg.id.uuidString == "C1C0A100-0000-4000-8000-000000022000")
        #expect(egg.facts.energyKcal == 140)
        #expect(egg.facts.nutrients[.vitaminC] == 0)
        #expect(egg.facts.nutrients[.vitaminE] == nil, "The table does not say")
        #expect(try egg.portions.contains(FoodPortion(name: "large", amount: 50)))
        #expect(egg.origin == .referenceTable)
        #expect(egg.unit == .grams)
    }

    @Test("Everyday words find the plain food first", arguments: [
        ("jajko", "Egg, raw"), ("egg", "Egg, raw"), ("jajka", "Egg, raw"), ("яйця", "Egg, raw"),
        ("banan", "Banana, flesh without skin, raw"), ("bananas", "Banana, flesh without skin, raw"),
        ("butter", "Butter, 80% fat minimum, unsalted"), ("masło", "Butter, 80% fat minimum, unsalted"),
        ("potato", "Potato, peeled, raw"), ("potatoes", "Potato, peeled, raw"), ("milk", "Milk, whole, UHT"),
        ("kurczak", "Chicken, breast, without skin, raw"),
    ])
    func everydayWords(text: String, name: String) throws {
        #expect(try ReferenceFoods().search(text).first?.name == name)
    }

    @Test("Nothing typed finds nothing, and results are limited") func limits() throws {
        let table = try ReferenceFoods()
        #expect(table.search(" ").isEmpty)
        #expect(table.search("raw", limit: 5).count == 5)
    }

    @Test("A damaged table is an error, never a wrong food", arguments: [
        "",
        "code\tname\tother\tportions\tkcal protein carbs fat magic",
        "h\th\th\th\tkcal protein carbs fat zinc\n1\tEgg\t\t\t1 1 1 1",
        "h\th\th\th\tkcal protein carbs fat zinc\n1\tEgg\t\t\t1 - 1 1 1",
        "h\th\th\th\tkcal protein carbs fat zinc\n1\tEgg\t\tlarge\t1 1 1 1 1",
        "h\th\th\th\tkcal protein carbs fat zinc\n1\tEgg\t\t",
        "h\th\th\th\tkcal protein carbs fat zinc\nx\tEgg\t\t\t1 1 1 1 1",
    ])
    func damaged(table: String) {
        #expect(throws: CocoaError.self) { try ReferenceFoods(table: table) }
    }
}
