import CoreGraphics
import SpindleVision
import Testing

extension SupplementLabelTests {
    @Test("The dose of one unit is not the dose of several", arguments: [
        "Porcja dzienna: 2 tabl.", "По 2 табл. на день", "Take 2 tabs daily", "Take 2 (two) capsules daily",
        "Serving Size 2 Rapid Release Capsules", "Serving size: 2", "Serving size: 15 gummies", "Take 2",
        "Przyjmować dwie kapsułki", "Вживати 3 капс.", "2", "Zażywać po 2 szt. dziennie",
        "1-2 kapsułki dziennie",
        "2 per day", "Dorośli: 2 szt.", "Use 3 each morning", "A couple of capsules daily", "½ tablet daily",
    ])
    func oneOfSeveral(serving: String) throws {
        for dose in [
            "300 mg per capsule",
            "300 mg w 1 kaps.",
            "300 мг в 1 табл.",
            "Ashwagandha 300 mg each",
        ] {
            let label = try #require(read(["Ashwagandha", serving, dose]))
            #expect(label.amount == nil, "\(dose)")
        }
    }

    @Test(
        "Pieces of another panel do not lend their number to the substance",
        arguments: ["Capsule shell", "Root extract", "Per capsule", "Serving"]
    )
    func splitPanel(title: String) throws {
        func piece(_ text: String, x: Double, width: Double) -> RecognizedPiece {
            RecognizedPiece(
                text: text,
                confidence: 1,
                start: CGPoint(x: x, y: 100),
                end: CGPoint(x: x + width, y: 100),
                height: 20
            )
        }
        let label = try #require(SupplementLabel(LabelScan(pieces: [
            piece("Vitamin B12", x: 0, width: 120),
            piece(title, x: 680, width: 125),
            piece("500 µg", x: 930, width: 60),
        ])))
        #expect(label.name == "Vitamin B12")
        #expect(label.amount == nil)
    }

    @Test("Distant right-hand panel numbers stay separate and Polish miedzy is not Copper")
    func panelGapAndFalseSubstanceNames() throws {
        let piece: (String, Double, Double, Double) -> RecognizedPiece = { text, x, y, width in
            RecognizedPiece(
                text: text,
                confidence: 1,
                start: CGPoint(x: x, y: y),
                end: CGPoint(x: x + width, y: y),
                height: 20
            )
        }
        let split = try #require(SupplementLabel(LabelScan(pieces: [
            piece("Vitamin B12", 0, 100, 120),
            piece("PABA", 680, 75, 80),
            piece("500 µg", 680, 100, 60),
        ])))
        #expect(split.name == "Vitamin B12")
        #expect(split.amount == nil)

        let polish = try #require(read(["Witamina C", "500 mg w 1 kapsułce", "Stosować między posiłkami"]))
        #expect(polish.name == "Vitamin C")
        #expect(polish.amount == "500")
        #expect(read(["LOT D12", "500 mg per capsule"]) == nil)
        #expect(read(["Batch K9", "100 mg per tablet"]) == nil)

        let elemental = try #require(read(["Magnez 1200 mg (cytrynian magnezu, w tym 200 mg magnezu)"]))
        #expect(elemental.name == "Magnesium")
        #expect(elemental.amount == "200")
    }

    @Test("A table of many substances has no single name") func aTableOfManySubstancesHasNoSingleName() {
        #expect(read(["Zinc 10 mg", "Iron 14 mg", "Copper 1 mg", "Selenium 55 µg"], tall: nil) == nil)
        #expect(read(["Multiwitamina", "Cynk 10 mg", "Żelazo 14 mg"])?.name == "Multivitamin")
    }

    @Test("A product known only by its filler has no name", arguments: [
        ["Elderberry", "300 mg per tablet", "Cellulose, magnesium stearate, silica"],
        ["Spirulina", "500 mg w 1 tabletce", "sole magnezowe kwasów tłuszczowych"],
        ["Spirulina", "500 mg per tablet", "magnesium salts of fatty acids"],
        ["Спіруліна", "500 мг в 1 таблетці", "магнієві солі жирних кислот"],
    ])
    func fillerIsNoProduct(rows: [String]) {
        #expect(read(rows) == nil)
    }

    @Test("A small ingredient is not the product of an unknown title", arguments: [
        ["Ginseng", "300 mg per capsule", "Vitamin C 80 mg"],
        ["Milk Thistle", "Serving size 1 capsule", "Calcium 100 mg 8%", "Milk Thistle Extract 300 mg"],
        ["Spirulina", "Serving size: 6 tablets", "Iron 2 mg 11%"],
        ["Skrzyp polny", "Cynk 10 mg"],
        ["Tran", "Witamina A 800 µg", "Witamina D 5 µg"],
        ["Ginkgo Biloba", "500 mg per capsule", "Contains Zinc"],
        ["Turmeric", "500 mg per capsule", "Zinc"],
        ["B-Complex", "100 mg per tablet", "Vitamin B6"],
        ["Moringa", "with Vitamin C", "500 mg"],
        ["Женьшень", "1 капсула містить", "Вітамін C 80 мг"],
        ["Ginseng with Vitamin C", "Ginseng extract 300 mg", "Vitamin C 80 mg"],
        ["Żeń-szeń z witaminą C", "Witamina C 80 mg"],
        ["Женьшень з вітаміном C", "Вітамін C 80 мг"],
        ["Ginseng + Vitamin C 80 mg"],
        ["with Vitamin C 80 mg", "Ginseng"],
        ["Cod Liver Oil 500 mg Vitamin A 375 µg", "Vitamin A 375 µg"],
        ["Tran 500 mg Witamina A 375 µg", "Witamina A 375 µg"],
        ["Жир печінки тріски 500 мг Вітамін A 375 мкг", "Вітамін A 375 мкг"],
        ["Ostropest Witamina E", "Ekstrakt z ostropestu 200 mg", "Witamina E 12 mg"],
        ["Женьшень Вітамін C", "Екстракт женьшеню 300 мг", "Вітамін C 80 мг"],
        ["MCT Oil Vitamin D3", "MCT Oil 1000 mg", "Vitamin D3 1000 IU"],
        ["CLA Vitamin E", "CLA 1000 mg", "Vitamin E 12 mg"],
        ["Ginseng / Vitamin C", "Vitamin C 80 mg"],
        ["Ginseng, Vitamin C", "Vitamin C 80 mg"],
        ["Ginseng – Vitamin C", "Vitamin C 80 mg"],
        ["Ginseng with added Vitamin C", "Vitamin C 80 mg"],
        ["Ginseng Vitamin C", "Ginseng extract 300 mg", "Vitamin C 80 mg"],
        ["Cod Liver Oil 500 mg incl. Vitamin A 375 µg"],
        ["Olej rybi z witaminą D", "Witamina D 5 µg"],
        ["Cod Liver Oil 500 mg, of which Vitamin A 375 µg"],
    ])
    func unknownTitle(rows: [String]) {
        #expect(read(rows) == nil)
    }

    @Test("A herb above an equally large vitamin is the product once it has an amount", arguments: [
        ("Ostropest", "Ekstrakt z ostropestu 200 mg"), ("Dynia", "Pestki dyni 200 mg"),
        ("CLA", "CLA 1000 mg"),
    ])
    func herbAboveVitamin(herb: String, extract: String) {
        func label(_ extra: String) -> SupplementLabel? {
            SupplementLabel(LabelScan(rows: [
                .init(text: herb, height: 17), .init(text: "Witamina E", height: 20),
                .init(text: extra, height: 5),
            ]))
        }
        #expect(label(extract) == nil)
        #expect(label("60 kapsułek")?.name == "Vitamin E")
    }

    @Test("Every large omega-3 row is the headline, and the table has the dose")
    func omegaInTwoLargeRows() {
        let label = SupplementLabel(LabelScan(rows: [
            .init(text: "Omega-3", height: 20), .init(text: "Omega-3 1000 mg", height: 17),
            .init(text: "Fish oil 2000 mg", height: 5), .init(text: "Omega-3 950 mg", height: 5),
            .init(text: "EPA 550 mg", height: 5), .init(text: "DHA 350 mg", height: 5),
        ]))
        #expect(label?.amount == "950")
    }

    @Test("A headline after a smaller ingredient is still the headline")
    func omegaHeadlineAfterIngredient() {
        let label = SupplementLabel(LabelScan(rows: [
            .init(text: "Vitamin E 12 mg"), .init(text: "Omega-3 1000 mg", height: 3),
            .init(text: "Fish oil 2000 mg"), .init(text: "EPA 360 mg"), .init(text: "DHA 240 mg"),
        ]))
        #expect(label?.name == "Omega-3")
        #expect(label?.amount == nil)
    }

    @Test("A product under a larger unknown brand is still read", arguments: [(2.1, "1000"), (2, nil)])
    func unknownBrand(height: Double, amount: String?) {
        let scan = LabelScan(rows: [
            .init(text: "PROZIS", height: 3), .init(text: "Vitamin C 1000 mg", height: height),
            .init(text: "60 tablets"),
        ])
        #expect(SupplementLabel(scan)?.amount == amount)
    }

    @Test("Text that names no supplement gives nothing") func textThatNamesNoSupplementGivesNothing() {
        #expect(read(["Shampoo", "250 ml", "Best before 2028"]) == nil)
        #expect(read([]) == nil)
    }

    @Test("Uncertain text is ignored") func uncertainTextIsIgnored() {
        let scan = LabelScan(rows: [.init(text: "Creatine 5 g", confidence: 0.1)])
        #expect(SupplementLabel(scan) == nil)
        let certain = LabelScan(rows: [.init(text: "Creatine 5 g", confidence: 0.3)])
        #expect(SupplementLabel(certain)?.amount == "5")
    }

    @Test("An ingredient never gets the amount of another", arguments: [
        ["Multivitamin", "Vitamin D3 K2 2000 IU 100 µg"],
        ["Multivitamin", "Iodine (as potassium iodide) 150 µg"],
        ["Multivitamin", "2000 IU Vitamin D3 100 µg Vitamin K2"],
    ])
    func ingredientsKeepTheirOwnAmounts(rows: [String]) throws {
        let ingredients = try #require(read(rows)).ingredients
        #expect(ingredients == (rows[1].hasPrefix("Iodine") ? ["Iodine 150 µg"] : []))
    }

    @Test("Ingredients in one row each keep the amount after them")
    func ingredientsInOneRow() throws {
        let label = try #require(read(["Multivitamin", "Vitamin D3 2000 IU Vitamin K2 100 µg"]))
        #expect(label.ingredients == ["Vitamin D3 2000 IU", "Vitamin K2 100 µg"])
    }

    @Test("Lists ingredients and the brand") func listsIngredientsAndTheBrand() throws {
        let label = try #require(read(
            ["OSTROVIT", "Magnez + B6", "Magnez 100 mg", "Witamina B6 1,4 mg"],
            tall: 1
        ))
        #expect(label.brand == "OstroVit")
        #expect(label.ingredients == ["Magnesium 100 mg", "Vitamin B6 1.4 mg"])
    }
}
