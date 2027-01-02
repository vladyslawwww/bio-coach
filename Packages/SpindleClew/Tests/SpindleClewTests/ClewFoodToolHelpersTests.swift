import Foundation
import SpindleClew
import SpindleDomain
import Testing

@Suite("Food tool helpers from Clew")
struct ClewFoodToolHelpersTests {
    private let noon = Date(timeIntervalSince1970: 1_800_014_400)

    @Test("Food log days stay Gregorian under non-Gregorian calendars and DST gaps") func logDays() throws {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = try #require(TimeZone(identifier: "UTC"))
        let labels = try ClewFood.logDays(date: nil, days: .number(3), now: noon, calendar: buddhist)
            .map(\.label)
        #expect(labels == ["2027-01-15", "2027-01-14", "2027-01-13"])

        var warsaw = Calendar(identifier: .gregorian)
        warsaw.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
        let early = try #require(
            warsaw.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 2, minute: 30))
        )
        let acrossDST = try ClewFood.logDays(
            date: .string("2026-03-30"), days: .number(3), now: early, calendar: warsaw
        ).map(\.label)
        #expect(acrossDST == ["2026-03-30", "2026-03-29", "2026-03-28"])
        #expect(try ClewFood.logDays(date: nil, days: .number(0), now: noon, calendar: warsaw).count == 1)
        #expect(try ClewFood.logDays(date: nil, days: .number(40), now: noon, calendar: warsaw).count == 31)
    }

    @Test("Only a saved home-cooked dish can be updated with cook_dish") func dishToUpdate() throws {
        let facts = try FoodFacts(energyKcal: 120, proteinGrams: 10, carbsGrams: 10, fatGrams: 4)
        let pack = try Food(name: "Pack", barcodes: ["5901234123457"], facts: facts, origin: .label)
        let dish = try Food(name: "Stew", facts: facts, origin: .cooked)
        #expect(try ClewFood.dishToUpdate(nil, in: [pack, dish]) == nil)
        #expect(try ClewFood.dishToUpdate(.null, in: [pack, dish]) == nil)
        #expect(try ClewFood.dishToUpdate(.string(dish.id.uuidString), in: [pack, dish]) == dish.id)
        let notCooked = try #require(throws: ClewFood.Problem.self) {
            try ClewFood.dishToUpdate(.string(pack.id.uuidString), in: [pack, dish])
        }
        #expect(notCooked.message.contains("home-cooked"))
        for bad in [BYOKJSONValue.string("not-a-uuid"), .string(UUID().uuidString), .number(1)] {
            #expect(throws: ClewFood.Problem.self) {
                try ClewFood.dishToUpdate(bad, in: [pack, dish])
            }
        }
    }

    @Test("No-op food writes omit mutation and undo metadata") func actionRecord() {
        let changed = ClewFood.actionRecord(
            toolName: "change_food",
            title: "Renamed food",
            detail: "Stew",
            isEmptyChange: false,
            undoPayload: "undo_food_change:abc"
        )
        #expect(changed.isMutation)
        #expect(changed.undoPayload == "undo_food_change:abc")
        let noop = ClewFood.actionRecord(
            toolName: "change_food",
            title: "Renamed food",
            detail: "Stew",
            isEmptyChange: true,
            undoPayload: "undo_food_change:abc"
        )
        #expect(!noop.isMutation)
        #expect(noop.undoPayload == nil)
    }

    private func yogurt() throws -> Food {
        try Food(
            name: "Yogurt",
            brand: "Sample",
            barcodes: ["5901234123457"],
            facts: FoodFacts(
                energyKcal: 100.126,
                proteinGrams: 14,
                carbsGrams: 5,
                fatGrams: 2,
                nutrients: [.salt: 0.1, .calcium: 120]
            ),
            portions: [FoodPortion(name: "Pack", amount: 150)],
            origin: .openFoodFacts
        )
    }

    @Test("A new name changes nothing else about a saved food") func rename() throws {
        let food = try yogurt()
        let renamed = try ClewFood.change(food, ["name": .string("  Skyr  "), "protein_g": .null])
        #expect(renamed.name == "Skyr")
        #expect(renamed.id == food.id)
        #expect(renamed.facts == food.facts)
        #expect(renamed.barcodes == food.barcodes)
        #expect(renamed.portions == food.portions)
        #expect(renamed.origin == .openFoodFacts)
        let longest = String(repeating: "a", count: 120)
        #expect(try ClewFood.change(food, ["name": .string(longest)]).name == longest)
        for name in [BYOKJSONValue.string(" "), .string(longest + "a"), .number(1)] {
            #expect(throws: ClewFood.Problem.self) { try ClewFood.change(food, ["name": name]) }
        }
        #expect(throws: ClewFood.Problem.self) { try ClewFood.change(food, ["name": .null]) }
    }

    @Test("A corrected number leaves the others exact and the food itself the same") func correctNumbers(
    ) throws {
        let food = try yogurt()
        let calcium = BYOKJSONValue.array([
            .object(["name": .string("calcium"), "amount": .number(150)]),
        ])
        let changed = try ClewFood.change(food, [
            "protein_g": .number(10), "nutrients": calcium, "source": .string("pack"),
        ])
        #expect(changed.id == food.id)
        #expect(changed.name == "Yogurt")
        #expect(changed.brand == "Sample")
        #expect(changed.barcodes == food.barcodes)
        #expect(changed.portions == food.portions)
        #expect(changed.facts.proteinGrams == 10)
        #expect(changed.facts.energyKcal == 100.126)
        #expect(changed.facts.nutrients == [.salt: 0.1, .calcium: 150])
        #expect(changed.origin == .label)
        let guess = try ClewFood.change(food, [
            "protein_g": .number(12), "source": .string("estimate"), "margin_percent": .number(20),
        ])
        #expect(guess.origin == .estimate)
        #expect(guess.estimateMargin == 0.2)
        #expect(guess.barcodes == food.barcodes)
        let dish = try Food(name: "Stew", facts: food.facts, origin: .cooked)
        let corrected = try ClewFood.change(dish, [
            "protein_g": .number(12), "source": .string("estimate"), "margin_percent": .number(20),
        ])
        #expect(corrected.estimateMargin == 0.2)
        #expect(try ClewFood.dishToUpdate(.string(dish.id.uuidString), in: [corrected]) == dish.id)
    }

    @Test("A correction that cannot be true is refused", arguments: [
        ["protein_g": .number(10)],
        ["protein_g": .number(99), "source": .string("pack")],
        ["nutrients": .string("calcium"), "source": .string("pack")],
        ["protein_g": .number(10), "source": .string("pack"), "unit": .string("ml")],
    ] as [[String: BYOKJSONValue]])
    func impossibleCorrection(fields: [String: BYOKJSONValue]) throws {
        let food = try yogurt()
        #expect(throws: ClewFood.Problem.self) { try ClewFood.change(food, fields) }
    }

    @Test("An amount in another unit than the food's is refused, and quarters are read back whole")
    func unitOfKnownFood() throws {
        let facts = try FoodFacts(energyKcal: 100, proteinGrams: 0, carbsGrams: 0, fatGrams: 11)
        let butter = try Food(name: "Butter, tbsp", unit: .servings, facts: facts, origin: .manual)
        func log(_ amount: Double, _ unit: BYOKJSONValue) throws -> FoodEntry? {
            try ClewFood.items(.array([.object([
                "food_id": .string(butter.id.uuidString), "amount": .number(amount), "unit": unit,
            ])]), loggedAt: noon) { _ in butter }.first?.entry
        }
        let problem = try #require(throws: ClewFood.Problem.self) { try log(2, .string("g")) }
        #expect(problem.message.contains("serving"))
        #expect(throws: ClewFood.Problem.self) { try log(2, .number(1)) }
        #expect(try log(2, .string("serving"))?.amount == 2)
        let logged = try log(0.25, .null)
        let quarter = try #require(logged)
        let utc = try #require(TimeZone(identifier: "UTC"))
        let read = ClewFood.record(of: quarter, timeZone: utc).objectValue?["amount"]
        #expect(read == .string("0.25 serving"))
    }
}
