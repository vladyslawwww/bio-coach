import CoreGraphics
import SpindleVision
import Testing

@Suite("Supplement labels")
struct SupplementLabelTests {
    private func read(_ rows: [String], tall: Int? = 0) -> SupplementLabel? {
        SupplementLabel(LabelScan(rows: rows.enumerated().map {
            LabelScan.Row(text: $0.element, height: $0.offset == tall ? 3 : 1)
        }))
    }

    struct Example: Sendable, CustomTestStringConvertible {
        let rows: [String]
        let name: String
        let dose: String?

        init(_ rows: [String], _ name: String, _ dose: String?) {
            (self.rows, self.name, self.dose) = (rows, name, dose)
        }

        var testDescription: String {
            rows.joined(separator: " | ")
        }
    }

    private static let examples: [Example] = [
        Example(
            ["Creatine Monohydrate", "Serving size: 5 g", "60 servings", "Net weight 300 g"],
            "Creatine",
            "5 g"
        ),
        Example(["KREATYNA 500 g", "Porcja: 3,5 g"], "Creatine", "3.5 g"),
        Example(["Witamina D3 2000 IU", "Suplement diety", "Ilość porcji: 120"], "Vitamin D3", "2000 IU"),
        Example(["Witamina D3", "50 µg (2000 j.m.) witamina D3"], "Vitamin D3", "2000 IU"),
        Example(["Вітамін D3 4 000 МО", "120 капсул"], "Vitamin D3", "4000 IU"),
        Example(["Вітамін С", "500 мг в 1 таблетці"], "Vitamin C", "500 mg"),
        Example(["Магній", "Дієтична добавка", "200 мг в 1 таблетці"], "Magnesium", "200 mg"),
        Example(["MAGNEZ + B6", "Magnez 100 mg", "Witamina B6 1,4 mg"], "Magnesium", "100 mg"),
        Example(["Vitamin B12 500 mcg"], "Vitamin B12", "500 µg"),
        Example(["Omega 3 500 mg"], "Omega-3", "500 mg"),
        Example(["Vitamin D3 4,000 IU"], "Vitamin D3", "4000 IU"),
        Example(["Vitamin C 90 mg"], "Vitamin C", "90 mg"),
        Example(["Witamina C 80 mg"], "Vitamin C", "80 mg"),
        Example(["Вітамін Е 12 мг"], "Vitamin E", "12 mg"),
        Example(["Vitamin D 2 000 IU"], "Vitamin D", "2000 IU"),
        Example(["Vitamin D 3"], "Vitamin D3", nil),
        Example(["Vitamin B12", "0.0024 mg per serving"], "Vitamin B12", "0.0024 mg"),
        Example(["Taurine 1 000,5 mg"], "Taurine", "1000.5 mg"),
        Example(["Magnesium (as magnesium citrate) 200 mg"], "Magnesium", "200 mg"),
        Example(["Magnez (z cytrynianu magnezu) 100 mg"], "Magnesium", "100 mg"),
        Example(["Cytrynian magnezu 1200 mg, w tym magnez 200 mg"], "Magnesium", "200 mg"),
        Example(["Magnesium citrate 2000 mg", "Magnesium 400 mg"], "Magnesium", "400 mg"),
        Example(["Zinc", "Serving size: 2 capsules", "Zinc 30 mg"], "Zinc", "30 mg"),
        Example(["Jod 0,150 mg"], "Iodine", "0.15 mg"),
        Example(["Ashwagandha", "600 mg per serving"], "Ashwagandha", "600 mg"),
        Example(["Vitamin D3 2’500 IU"], "Vitamin D3", "2500 IU"),
        Example(["Zinc 20 mg (zinc gluconate)"], "Zinc", "20 mg"),
        Example(["Zinc 20 mg (zinc gluconate 140 mg)"], "Zinc", "20 mg"),
        Example(["Vitamin D3", "Serving size: 2 gummies", "Vitamin D3 800 IU"], "Vitamin D3", "800 IU"),
        Example(["Вітамін D3", "Добавка дієтична", "Вітамін D3 400 МО/крапля"], "Vitamin D3", "400 IU"),
        Example(["OstroVit Vitamin C 1000 mg high strength"], "Vitamin C", "1000 mg"),
        Example(["Witamina C 80 mg 100% RWS"], "Vitamin C", "80 mg"),
        Example(["Vitamin C 80 mg (NRV: 100 %*)"], "Vitamin C", "80 mg"),
        Example(["Vitamin C 500 mg 60 capsules"], "Vitamin C", "500 mg"),
        Example(["Creatine", "1 scoop (5 g)"], "Creatine", "5 g"),
        Example(["Jod (jako jodek potasu) 150 µg"], "Iodine", "150 µg"),
        Example(["Witamina C (askorbinian wapnia) 500 mg"], "Vitamin C", "500 mg"),
    ]

    @Test("Reads the name and dose", arguments: examples)
    func readsTheNameAndDose(example: Example) throws {
        let label = try #require(read(example.rows))
        #expect(label.name == example.name)
        #expect(label.amount.map { "\($0) \(label.unit ?? "")" } == example.dose)
    }

    @Test("Leaves an unclear dose empty", arguments: [
        // The pack, not a dose.
        ["Kreatyna", "Masa netto 500 g"],
        ["Creatine 300 g"],
        // The salt's weight, not the magnesium in it.
        ["Cytrynian magnezu 1 200 mg"],
        ["Магній цитрат", "200 мг в 1 таблетці"],
        ["Magnesium", "2 capsules (1,200 mg total weight)"],
        ["Ashwagandha", "2 capsules (1200 mg)"],
        // Either 1.4 or 1400, depending on the country.
        ["Taurine 1,400 mg"],
        // The first column is per 100 g.
        ["Witamina D3", "w 100 g w porcji", "Witamina D3 50 µg (2000 j.m.) 10 µg"],
        ["Witamina D3", "50 µg (2000 j.m.) witamina D3 10 µg"],
        // Half of a two-capsule serving.
        ["Magnesium", "Serving size: 2 capsules", "100 mg per capsule"],
        ["Magnesium", "Serving size: 2 capsules", "Magnesium 100 mg per capsule"],
        // A capsule's weight is not its content.
        ["Ashwagandha", "Serving size 1 capsule (0.6 g)"],
        ["Ashwagandha", "per 100 g 400 mg"],
        ["Creatine", "Serving size 1,000 g"],
        ["Ashwagandha serving size: 2 capsules (1200 mg total weight)"],
        ["Creatine 5 g gross weight"],
        ["Vitamin C 500 mg equivalent"],
        // The salt the mineral comes from.
        ["Zinc (from 140 mg zinc gluconate)"],
        ["Zinc, 140 mg zinc gluconate"],
        // A serving of a flavoured powder holds less creatine than it weighs.
        ["Creatine", "Serving size: 6 g", "Per 100 g Per serving", "Creatine monohydrate 83 g 5 g"],
        // One of two drops, gummies or tablets.
        ["Вітамін D3", "Розмір порції: 2 краплі", "Вітамін D3 400 МО/крапля"],
        ["Vitamin D3", "Serving Size: 2 Gummies", "Vitamin D3 400 IU per gummy"],
        ["Witamina C", "Stosować dwie tabletki dziennie", "Witamina C 500 mg w 1 tabletce"],
        // A range, a fraction and a product.
        ["Vitamin B12 4–8 mcg"],
        ["Vitamin B12 4 - 8 mcg"],
        ["Melatonin 1/2 mg"],
        ["Vitamin C 2 x 500 mg"],
        // The end of a longer number, or half of a product.
        ["Vitamin B6 1, 4 mg"],
        ["Vitamin B6 1·4 mg"],
        ["Vitamin D3 2, 500 IU"],
        ["Vitamin B12 4 and 8 mcg"],
        ["Vitamin C 500 mg × 2"],
        // 500 of D3 or 3500 of D.
        ["Vitamin D 3 500 IU"],
        ["Vitamin K 2 100 µg"],
        ["Zinc (as zinc gluconate 140 mg)"],
        ["Zinc as zinc gluconate 140 mg"],
        // One of several.
        ["Vitamin D3", "Serving size: 20 drops", "400 IU per drop"],
        ["Ashwagandha", "Serving size: two (2) capsules", "300 mg per capsule"],
        ["Ashwagandha", "Przyjmować 2 tabletki na dobę", "300 mg w 1 tabletce"],
        ["Ашваганда", "Вживати по 2 таблетки", "300 мг в 1 таблетці"],
        ["Ashwagandha", "Serving size", "2 capsules", "300 mg per capsule"],
        ["Ashwagandha", "Serving size: 2 capsules", "Ashwagandha 500 mg each"],
        // The weight of the capsules.
        ["Creatine", "Serving size: 4 capsules (4.8 g)"],
        ["BCAA", "Serving size: 4 capsules (4.8 g)"],
        ["BCAA 4 capsules (4.8 g)"],
        ["Ashwagandha", "Per 100 grams", "Ashwagandha 400 mg"],
        ["Ashwagandha", "w 100 gramach", "Ashwagandha 400 mg"],
        ["Ашваганда", "на 100 грамів", "Ашваганда 400 мг"],
        // Nobody sells half a gram of it.
        ["Vitamin B12", "500 mg per capsule"],
        // A limit.
        ["Vitamin D3", "Max dose 4000 IU"],
    ])
    func leavesAnUnclearDoseEmpty(rows: [String]) throws {
        let label = try #require(read(rows))
        #expect(label.name != nil)
        #expect(label.amount == nil)
        #expect(label.unit == nil)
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
            piece("500 mg", x: 930, width: 60),
        ])))
        #expect(label.name == "Vitamin B12")
        #expect(label.amount == nil)
    }

    @Test("A table of many substances has no single name") func aTableOfManySubstancesHasNoSingleName() {
        #expect(read(["Zinc 10 mg", "Iron 14 mg", "Copper 1 mg", "Selenium 55 µg"], tall: nil) == nil)
        #expect(read(["Multiwitamina", "Cynk 10 mg", "Żelazo 14 mg"])?.name == "Multivitamin")
    }

    @Test("Text that names no supplement gives nothing") func textThatNamesNoSupplementGivesNothing() {
        #expect(read(["Shampoo", "250 ml", "Best before 2028"]) == nil)
        #expect(read([]) == nil)
    }

    @Test("Uncertain text is ignored") func uncertainTextIsIgnored() {
        let scan = LabelScan(rows: [.init(text: "Creatine 5 g", confidence: 0.1)])
        #expect(SupplementLabel(scan) == nil)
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
