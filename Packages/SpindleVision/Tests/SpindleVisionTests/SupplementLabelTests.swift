import SpindleVision
import Testing

@Suite("Supplement labels")
struct SupplementLabelTests {
    private func label(_ rows: [String], tall: Int? = 0) -> SupplementLabel? {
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
    ]

    @Test("Reads the name and dose", arguments: examples)
    func readsTheNameAndDose(example: Example) throws {
        let label = try #require(label(example.rows))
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
    ])
    func leavesAnUnclearDoseEmpty(rows: [String]) throws {
        let label = try #require(label(rows))
        #expect(label.name != nil)
        #expect(label.amount == nil)
        #expect(label.unit == nil)
    }

    @Test("A table of many substances has no single name") func aTableOfManySubstancesHasNoSingleName() {
        #expect(label(["Zinc 10 mg", "Iron 14 mg", "Copper 1 mg", "Selenium 55 µg"], tall: nil) == nil)
        #expect(label(["Multiwitamina", "Cynk 10 mg", "Żelazo 14 mg"])?.name == "Multivitamin")
    }

    @Test("Text that names no supplement gives nothing") func textThatNamesNoSupplementGivesNothing() {
        #expect(label(["Shampoo", "250 ml", "Best before 2028"]) == nil)
        #expect(label([]) == nil)
    }

    @Test("Uncertain text is ignored") func uncertainTextIsIgnored() {
        let scan = LabelScan(rows: [.init(text: "Creatine 5 g", confidence: 0.1)])
        #expect(SupplementLabel(scan) == nil)
    }

    @Test("Lists ingredients and the brand") func listsIngredientsAndTheBrand() throws {
        let label = try #require(label(
            ["OSTROVIT", "Magnez + B6", "Magnez 100 mg", "Witamina B6 1,4 mg"],
            tall: 1
        ))
        #expect(label.brand == "OstroVit")
        #expect(label.ingredients == ["Magnesium 100 mg", "Vitamin B6 1.4 mg"])
    }
}
