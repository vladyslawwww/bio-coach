import Foundation
import SpindleDomain
import Testing

@Suite("Food search")
struct FoodSearchTests {
    private func find(_ text: String, in foods: [[String]], limit: Int = 10) -> [String] {
        FoodSearch(text)?.matches(in: foods, names: { FoodSearch.Names($0) }, limit: limit)
            .map { $0[0] } ?? []
    }

    @Test("Accents, case, word order and the Polish l do not matter", arguments: [
        "bułka żytnia", "BULKA ZYTNIA", "żytnia bułka", "zyt bul", " bulka,zytnia! ",
    ])
    func forgivesTyping(text: String) {
        #expect(find(text, in: [["Masło"], ["Bułka żytnia"], ["Bułka"]]) == ["Bułka żytnia"])
    }

    @Test("Other names and other endings find a food", arguments: [
        ("jajka", "Egg, raw"), ("яйця", "Egg, raw"), ("eggs", "Egg, raw"), ("bananów", "Banana, raw"),
    ])
    func otherNames(text: String, expected: String) {
        let foods = [["Egg, raw", "jajko", "яйце"], ["Banana, raw", "banan"]]
        #expect(find(text, in: foods) == [expected])
    }

    @Test("An ending may add two letters, not three") func longerEndings() {
        #expect(find("jajko", in: [["Jajkami"], ["Jajkamix"]]) == ["Jajkami"])
    }

    @Test("The whole word comes before longer words, and a plain food before a dish with it")
    func ranking() {
        let foods = [["Eggplant"], ["Pasta with egg"], ["Egg, raw"], ["Egg"]]
        #expect(find("egg", in: foods) == ["Egg", "Egg, raw", "Pasta with egg", "Eggplant"])
        #expect(find("egg", in: foods, limit: 1) == ["Egg"])
        #expect(
            find("rice", in: [["Rice B"], ["Rice A"]]) == ["Rice B", "Rice A"],
            "Equal matches keep order"
        )
    }

    @Test("A common food comes before a shorter rare one") func commonFoods() {
        let foods = [("Rice flour", false), ("Rice, white, cooked", true), ("Ricotta", true), ("Rice", false)]
        let found = FoodSearch("rice")?.matches(
            in: foods, names: { FoodSearch.Names([$0.0], isCommon: $0.1) }, limit: 9
        )
        #expect(found?.map(\.0) == ["Rice, white, cooked", "Rice", "Rice flour"])
    }

    @Test("Short words need their beginning, and every typed word must match", arguments: [
        "ego", "egg milk", "gg",
    ])
    func noMatch(text: String) {
        #expect(find(text, in: [["Egg, raw"]]).isEmpty)
    }

    @Test("Nothing typed is not a search", arguments: ["", "  ", "-,!"])
    func empty(text: String) {
        #expect(FoodSearch(text) == nil)
    }

    @Test("A food without a usable name is never found") func blankNames() {
        #expect(find("egg", in: [[""], []]).isEmpty)
    }
}

@Test("Recent foods come newest first, once, with their last amount, without deleted ones")
func recentFoods() throws {
    let facts = try FoodFacts(energyKcal: 1, proteinGrams: 1, carbsGrams: 1, fatGrams: 1)
    let foods = try ["Bread", "Milk", "Gone"].map { try Food(name: $0, facts: facts, origin: .manual) }
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let entries = try [(0, 50), (1, 200), (0, 80), (2, 10)].enumerated().map { offset, item in
        try FoodEntry(
            food: foods[item.0], amount: Double(item.1), loggedAt: start.addingTimeInterval(Double(offset))
        )
    }
    let recent = RecentFood.list(from: entries, foods: Array(foods.prefix(2)))
    #expect(recent.map(\.food.name) == ["Bread", "Milk"])
    #expect(recent.map(\.lastAmount) == [80, 200])
    #expect(recent[0].id == foods[0].id)
    let perServing = try Food(
        id: foods[0].id, name: "Bread", unit: .servings, facts: facts, origin: .manual
    )
    #expect(RecentFood.list(from: entries, foods: [perServing]).map(\.lastAmount) == [nil])
}
