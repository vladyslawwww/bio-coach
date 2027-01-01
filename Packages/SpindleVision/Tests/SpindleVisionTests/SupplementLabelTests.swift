import SpindleVision
import Testing

@Suite("Supplement labels")
struct SupplementLabelTests {
    private func label(_ rows: [String], tall: Int? = 0) -> SupplementLabel? {
        SupplementLabel(LabelScan(rows: rows.enumerated().map {
            LabelScan.Row(text: $0.element, height: $0.offset == tall ? 3 : 1)
        }))
    }

    @Test("Reads the name and dose", arguments: [
        (
            ["Creatine Monohydrate", "Serving size: 5 g", "60 servings", "Net weight 300 g"],
            "Creatine",
            "5",
            "g"
        ),
        (["KREATYNA 500 g", "Porcja: 3,5 g"], "Creatine", "3.5", "g"),
        (["Witamina D3 2000 IU", "Suplement diety", "Ilość porcji: 120"], "Vitamin D3", "2000", "IU"),
        (["Witamina D3", "50 µg (2000 j.m.) witamina D3"], "Vitamin D3", "2000", "IU"),
        (["Вітамін D3 4 000 МО", "120 капсул"], "Vitamin D3", "4000", "IU"),
        (["Вітамін С", "500 мг в 1 таблетці"], "Vitamin C", "500", "mg"),
        (["Магній цитрат", "Дієтична добавка", "200 мг в 1 таблетці"], "Magnesium", "200", "mg"),
        (["MAGNEZ + B6", "Magnez 100 mg", "Witamina B6 1,4 mg"], "Magnesium", "100", "mg"),
        (["Vitamin B12 500 mcg"], "Vitamin B12", "500", "µg"),
        (["Omega 3 500 mg"], "Omega-3", "500", "mg"),
        (["Vitamin D3 4,000 IU"], "Vitamin D3", "4000", "IU"),
        (["Jod 0,150 mg"], "Iodine", "0.15", "mg"),
        (["Ashwagandha", "600 mg per serving"], "Ashwagandha", "600", "mg"),
    ])
    func readsTheNameAndDose(rows: [String], name: String, amount: String, unit: String) throws {
        let label = try #require(label(rows))
        #expect(label.name == name)
        #expect(label.amount == amount)
        #expect(label.unit == unit)
    }

    @Test("Leaves an unclear dose empty", arguments: [
        // The pack, not a dose.
        ["Kreatyna", "Masa netto 500 g"],
        ["Creatine 300 g"],
        // Two different amounts: salt and elemental magnesium.
        ["Magnesium citrate 2000 mg", "Magnesium 400 mg"],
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
