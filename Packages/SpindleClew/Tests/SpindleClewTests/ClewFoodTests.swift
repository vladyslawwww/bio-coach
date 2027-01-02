import Foundation
import SpindleClew
import SpindleDomain
import Testing

@Suite("Food from Clew")
struct ClewFoodTests {
    private let noon = Date(timeIntervalSince1970: 1_800_014_400)

    private static func nutrient(_ name: String, _ amount: Double) -> BYOKJSONValue {
        .array([.object(["name": .string(name), "amount": .number(amount)])])
    }

    private static let pizza: [String: BYOKJSONValue] = [
        "name": .string("Pizza"), "source": .string("estimate"), "margin_percent": .number(25),
        "energy_kcal": .number(260), "protein_g": .number(11), "carbs_g": .number(32), "fat_g": .number(10),
        "nutrients": nutrient("fiber", 2), "amount": .number(300),
    ]

    private func log(_ fields: [String: BYOKJSONValue], known: [Food] = []) throws -> [ClewFood] {
        try ClewFood.items(.array([.object(fields)]), loggedAt: noon) { id in known.first { $0.id == id } }
    }

    private func pizza(_ changes: [String: BYOKJSONValue]) -> [String: BYOKJSONValue] {
        Self.pizza.merging(changes) { $1 }
    }

    @Test("An estimate is logged for the amount eaten and keeps how far off it could be") func estimate(
    ) throws {
        let item = try #require(log(pizza(["amount_margin_percent": .number(20)])).first)
        #expect(item.food.origin == .estimate)
        #expect(item.food.unit == .grams)
        #expect(item.entry.facts.energyKcal == 780)
        #expect(item.entry.facts.nutrients == [.fiber: 6])
        #expect(item.entry.loggedAt == noon)
        #expect(abs((item.entry.estimateMargin ?? 0) - 0.45) < 0.0001)
    }

    @Test("Numbers from a pack are not an estimate and keep the barcode") func pack() throws {
        let fields = pizza([
            "source": .string("pack"), "barcode": .string("5901234123457"), "brand": .string("Sample"),
            "margin_percent": .null, "unit": .string("ml"),
        ])
        let item = try #require(log(fields).first)
        #expect(item.food.origin == .label)
        #expect(item.food.barcodes == ["5901234123457"])
        #expect(item.food.brand == "Sample")
        #expect(item.food.unit == .milliliters)
        #expect(item.entry.estimateMargin == nil)
    }

    @Test("A known food keeps its own numbers, whatever Clew sends") func knownFood() throws {
        let facts = try FoodFacts(energyKcal: 140, proteinGrams: 12.6, carbsGrams: 0.7, fatGrams: 9.5)
        let egg = try Food(name: "Egg, raw", facts: facts, origin: .referenceTable)
        let item = try #require(log(pizza(["food_id": .string(egg.id.uuidString)]), known: [egg]).first)
        #expect(item.food == egg)
        #expect(item.entry.facts.energyKcal == 420)
        #expect(throws: ClewFood.Problem.self) {
            try log(pizza(["food_id": .string(UUID().uuidString)]), known: [egg])
        }
    }

    struct Mistake: Sendable {
        let field: String
        let value: BYOKJSONValue
        let reason: String

        init(_ field: String, _ value: BYOKJSONValue, _ reason: String) {
            self.field = field
            self.value = value
            self.reason = reason
        }
    }

    @Test("What cannot be true is sent back with a reason", arguments: [
        Mistake("name", .string(" "), "name"), Mistake("source", .null, "source"),
        Mistake("unit", .string("cup"), "unit"), Mistake("amount", .number(0), "amount"),
        Mistake("amount", .null, "amount"),
        Mistake("amount_margin_percent", .number(101), "amount_margin_percent"),
        Mistake("margin_percent", .null, "margin_percent"),
        Mistake("margin_percent", .number(4), "margin_percent"),
        Mistake("protein_g", .null, "protein_g"), Mistake("fat_g", .number(-1), "negative"),
        Mistake("energy_kcal", .number(911), "100 g"), Mistake("carbs_g", .number(85), "100 g"),
        Mistake("energy_kcal", .number(120), "266 kcal"), Mistake("energy_kcal", .number(600), "alcohol_g"),
        Mistake("nutrients", nutrient("fiber", 60), "without fibre"),
        Mistake("nutrients", nutrient("sugars", 40), "sugars"),
        Mistake("nutrients", nutrient("saturates", 12), "saturates"),
        Mistake("nutrients", nutrient("salt", 200), "salt"),
        Mistake("nutrients", nutrient("vitaminC", 200_000), "vitaminC"),
        Mistake("nutrients", .array([.object(["name": .string("iron")])]), "iron"),
        Mistake("nutrients", nutrient("vitaminC", 60000), "vitaminC"),
        Mistake("nutrients", nutrient("iron", 8000), "iron"),
        Mistake("alcohol_g", .number(95), "100 g"), Mistake("alcohol_g", .string("inf"), "alcohol_g"),
        Mistake("alcohol_g", .number(-1), "alcohol_g"), Mistake("unit", .number(1), "unit"),
        Mistake("name", .string(String(repeating: "a", count: 121)), "120"),
        Mistake("amount", .number(5001), "amount"),
        Mistake("nutrients", .object(["iron": .number(5)]), "nutrients"),
        Mistake("nutrients", nutrient("joy", 1), "joy"),
    ])
    func refuses(mistake: Mistake) throws {
        let problem = try #require(throws: ClewFood.Problem.self) {
            try log(pizza([mistake.field: mistake.value]))
        }
        #expect(problem.message.contains(mistake.reason))
    }

    @Test("A pack may round and use sweeteners, but not state kilojoules as kcal") func packEnergy() throws {
        func pack(_ energy: Double, protein: Double, carbs: Double, fat: Double, alcohol: Double = 0) throws {
            _ = try log(pizza([
                "source": .string("pack"), "margin_percent": .null, "nutrients": .null,
                "energy_kcal": .number(energy), "protein_g": .number(protein), "carbs_g": .number(carbs),
                "fat_g": .number(fat), "alcohol_g": .number(alcohol),
            ]))
        }
        try pack(60, protein: 11, carbs: 4, fat: 0)
        try pack(0, protein: 0, carbs: 100, fat: 0)
        try pack(0, protein: 0, carbs: 0, fat: 0)
        try pack(85, protein: 0, carbs: 3, fat: 0, alcohol: 10.4)
        #expect(throws: ClewFood.Problem.self) { try pack(251, protein: 11, carbs: 4, fat: 0) }
        #expect(throws: ClewFood.Problem.self) { try pack(0, protein: 0, carbs: 0, fat: 50) }
    }

    @Test("Real packs and foods with extreme numbers are accepted", arguments: [
        ["source": .string("pack"), "nutrients": nutrient("iodine", 250_000)],
        ["nutrients": nutrient("iodine", 250_000)],
        ["source": .string("pack"), "unit": .string("ml"), "nutrients": nutrient("vitaminB12", 877)],
        [
            "unit": .string("ml"), "energy_kcal": .number(433), "protein_g": .number(0),
            "carbs_g": .number(117), "fat_g": .number(0), "nutrients": .null,
        ],
    ] as [[String: BYOKJSONValue]])
    func extremes(fields: [String: BYOKJSONValue]) throws {
        #expect(try log(pizza(fields)).count == 1)
    }

    @Test(
        "A barcode needs 8 to 14 digits",
        arguments: ["1234567", "123456789012345", "59012341234AB", "٥٩٠١٢٣٤١٢٣٤٥٧"]
    )
    func barcodes(code: String) {
        #expect(throws: ClewFood.Problem.self) {
            try log(pizza(["source": .string("pack"), "barcode": .string(code)]))
        }
    }

    @Test("Limits themselves are allowed, and a serving may hold more than 100 g") func limits() throws {
        let fat: [String: BYOKJSONValue] = [
            "energy_kcal": .number(910), "protein_g": .number(0), "carbs_g": .number(4),
            "fat_g": .number(101), "nutrients": .null, "margin_percent": .number(5),
        ]
        #expect(try log(pizza(fat)).first?.food.estimateMargin == 0.05)
        let plate = pizza([
            "unit": .string("serving"), "amount": .number(1), "energy_kcal": .number(1200),
            "protein_g": .number(50), "carbs_g": .number(130), "fat_g": .number(53),
        ])
        #expect(try log(plate).first?.entry.facts.energyKcal == 1200)
        let wine = pizza([
            "energy_kcal": .number(85), "protein_g": .number(0), "carbs_g": .number(3), "fat_g": .number(0),
            "nutrients": .null, "alcohol_g": .number(10.4),
        ])
        #expect(try log(wine).first?.food.facts.energyKcal == 85, "Alcohol has energy of its own")
        let maxGrams = pizza([
            "energy_kcal": .number(200), "protein_g": .number(50), "carbs_g": .number(0),
            "fat_g": .number(0), "nutrients": .null, "amount": .number(5000),
        ])
        #expect(try log(maxGrams).first?.entry.facts.energyKcal == 10000)
        let maxServings = pizza([
            "unit": .string("serving"), "amount": .number(20), "energy_kcal": .number(500),
            "protein_g": .number(25), "carbs_g": .number(100), "fat_g": .number(0), "nutrients": .null,
        ])
        #expect(try log(maxServings).first?.entry.facts.energyKcal == 10000)
        let maxServingPack = pizza([
            "source": .string("pack"), "margin_percent": .null, "unit": .string("serving"),
            "amount": .number(1), "energy_kcal": .number(5000), "protein_g": .number(0),
            "carbs_g": .number(2000), "fat_g": .number(0), "nutrients": .null,
        ])
        #expect(try log(maxServingPack).first?.food.facts.energyKcal == 5000)
        let ironLimit = try #require(Nutrient.iron.dailyReference) * 500
        #expect(try log(pizza(["nutrients": Self.nutrient("iron", ironLimit)])).count == 1)
        let exactTolerance = pizza([
            "energy_kcal": .number(25), "protein_g": .number(0), "carbs_g": .number(0),
            "fat_g": .number(0), "nutrients": .null,
        ])
        #expect(try log(exactTolerance).first?.food.facts.energyKcal == 25)
    }

    @Test("A serving and an entry have limits that catch a wrong unit") func slips() throws {
        func plate(_ changes: [String: BYOKJSONValue]) -> [String: BYOKJSONValue] {
            pizza(["unit": .string("serving"), "amount": .number(1)]).merging(changes) { $1 }
        }
        #expect(throws: ClewFood.Problem.self) { try log(plate(["amount": .number(300)])) }
        #expect(throws: ClewFood.Problem.self) { try log(plate(["energy_kcal": .number(5001)])) }
        #expect(throws: ClewFood.Problem.self) { try log(plate(["carbs_g": .number(2000)])) }
        let oil = pizza([
            "energy_kcal": .number(900), "protein_g": .number(0), "carbs_g": .number(0),
            "fat_g": .number(100), "nutrients": .null, "amount": .number(1200),
        ])
        #expect(throws: ClewFood.Problem.self) { try log(oil) }
    }

    @Test("A correction changes only what was sent, and refuses what it cannot read") func correction(
    ) throws {
        let entry = try #require(log(pizza([:])).first).entry
        let earlier = noon.addingTimeInterval(-600)
        let moved = try ClewFood.correct(entry, amount: nil, loggedAt: earlier)
        #expect(moved.loggedAt == earlier)
        #expect(moved.amount == 300)
        let halved = try ClewFood.correct(entry, amount: .number(150), loggedAt: nil)
        #expect(halved.id == entry.id)
        #expect(halved.loggedAt == noon)
        #expect(halved.facts.energyKcal == 390)
        let zeroProblem = try #require(throws: ClewFood.Problem.self) {
            try ClewFood.correct(entry, amount: .number(0), loggedAt: nil)
        }
        #expect(zeroProblem.message.contains("above 0"))
        for amount in [BYOKJSONValue.number(-5), .string("half"), .number(50000)] {
            #expect(throws: ClewFood.Problem.self) {
                try ClewFood.correct(entry, amount: amount, loggedAt: nil)
            }
        }
        #expect(try ClewFood.isDeletion(.bool(true)))
        #expect(try !ClewFood.isDeletion(.bool(false)))
        #expect(try !ClewFood.isDeletion(nil))
        #expect(throws: ClewFood.Problem.self) { try ClewFood.isDeletion(.string("yes")) }
    }
}

extension ClewFoodTests {
    @Test("A meal has 1 to 30 items") func count() throws {
        func meal(_ count: Int) throws -> Int {
            let rows = Array(repeating: BYOKJSONValue.object(Self.pizza), count: count)
            return try ClewFood.items(.array(rows), loggedAt: noon) { _ in nil }.count
        }
        #expect(try meal(30) == 30)
        #expect(throws: ClewFood.Problem.self) { try meal(0) }
        #expect(throws: ClewFood.Problem.self) { try meal(31) }
    }

    @Test("Times are local, and never in the future") func times() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
        func time(_ text: String?) throws -> TimeInterval {
            try ClewFood.time(text.map(BYOKJSONValue.string), now: noon, calendar: calendar)
                .timeIntervalSince(noon)
        }
        #expect(try time(nil) == 0)
        #expect(try time("2027-01-15") == 0)
        #expect(try time("2027-01-14") == -86400)
        #expect(try time("2027-01-15T12:30") == -1800)
        #expect(try time("2027-01-15 12:30:20") == -1780)
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = try #require(TimeZone(identifier: "UTC"))
        #expect(try ClewFood.time(.string("2027-01-15T12:00"), now: noon, calendar: buddhist) == noon)
        let early = try #require(
            calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 2, minute: 30))
        )
        let dstDay = try ClewFood.time(.string("2026-03-29"), now: early, calendar: calendar)
        #expect(calendar.dateComponents([.year, .month, .day], from: dstDay) == DateComponents(
            year: 2026, month: 3, day: 29
        ))
        #expect(throws: ClewFood.Problem.self) {
            try ClewFood.time(.number(2027), now: noon, calendar: calendar)
        }
        for text in [
            "2027-01-15T13:01",
            "2027-01-16",
            "2027-02-30",
            "2026-13-01",
            "yesterday",
            "2027-01",
            "0001-01-01",
            "2027-01-15T12:30Z",
            "2027-01-15T12:30:00+01:00",
            "2027-01-15T12:30:60",
            "2026-١٢-01",
        ] {
            #expect(throws: ClewFood.Problem.self) { try time(text) }
        }
    }

    @Test("Renaming a saved food keeps its ID, numbers and barcodes") func renameFood() throws {
        let item = try #require(log(pizza([
            "source": .string("pack"), "barcode": .string("5901234123457"), "margin_percent": .null,
        ])).first)
        let renamed = try ClewFood.rename(item.food, name: .string("  Homemade pizza  "))
        #expect(renamed.id == item.food.id)
        #expect(renamed.name == "Homemade pizza")
        #expect(renamed.facts == item.food.facts)
        #expect(renamed.barcodes == item.food.barcodes)
        let exact120 = String(repeating: "a", count: 120)
        #expect(try ClewFood.rename(item.food, name: .string(exact120)).name == exact120)
        #expect(throws: ClewFood.Problem.self) { try ClewFood.rename(item.food, name: .string(" ")) }
        #expect(throws: ClewFood.Problem.self) {
            try ClewFood.rename(item.food, name: .string(String(repeating: "a", count: 121)))
        }
        #expect(throws: ClewFood.Problem.self) { try ClewFood.rename(item.food, name: nil) }
    }

    @Test("Unknown nutrients stay unknown, and partly known ones read as at least") func records() throws {
        let items = try log(pizza([:])) + log(pizza(["nutrients": .null, "amount": .number(100)]))
        let food = try #require(ClewFood.record(of: items[1].food).objectValue)
        #expect(food["fiber_g"] == nil)
        #expect(ClewFood.record(of: items[0].food).objectValue?["fiber_g"]?.doubleValue == 2)
        #expect(food["numbers_for"]?.stringValue == "100 g")
        #expect(food["margin_percent"]?.doubleValue == 25)

        let utc = try #require(TimeZone(identifier: "UTC"))
        let entry = try #require(ClewFood.record(of: items[0].entry, timeZone: utc).objectValue)
        #expect(entry["amount"]?.stringValue == "300 g")
        #expect(entry["eaten_at"]?.stringValue?.hasPrefix("2027-01-15T12:00:00") == true)
        #expect(entry["entry_id"]?.stringValue == items[0].entry.id.uuidString)

        let day = ClewFood.record(of: FoodTotals(items.map(\.entry)), day: "2027-01-15").objectValue
        #expect(day?["energy_kcal"]?.doubleValue == 1040)
        #expect(day?["energy_could_be_off_by_kcal"]?.doubleValue == 260)
        let fiber = day?["nutrients"]?.objectValue?["fiber_g"]?.objectValue
        #expect(fiber == ["at_least": .number(6), "known_for_foods": .number(1)])
    }
}
