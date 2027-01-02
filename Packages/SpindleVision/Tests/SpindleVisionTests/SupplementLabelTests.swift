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
        // The front of a pack.
        Example(["VITAMIN D3", "2000 IU", "120 softgels"], "Vitamin D3", "2000 IU"),
        Example(["WITAMINA D3", "2000 j.m.", "120 kapsułek"], "Vitamin D3", "2000 IU"),
        Example(["ВІТАМІН D3", "2000 МО", "120 капсул"], "Vitamin D3", "2000 IU"),
        Example(["Ashwagandha", "600 mg w 1 kapsułce", "Ilość porcji: 60"], "Ashwagandha", "600 mg"),
        Example(
            ["Ashwagandha", "Take 1 capsule 2 times daily with 200 ml of water", "300 mg per capsule"],
            "Ashwagandha",
            "300 mg"
        ),
        Example(
            ["Ashwagandha", "Porcja: 1 kaps. Porcji: 60 porcji", "300 mg w 1 kaps."],
            "Ashwagandha",
            "300 mg"
        ),
        Example(["Melatonin", "1 mg", "Take 1 tablet 30 minutes before bed"], "Melatonin", "1 mg"),
        Example(["Ashwagandha", "1 tabl. zawiera 300 mg"], "Ashwagandha", "300 mg"),
        Example(["Magnez 200 mg w 2 tabletkach"], "Magnesium", "200 mg"),
        Example(["Taurine 1.000,5 mg"], "Taurine", "1000.5 mg"),
        Example(["Taurine 1,000,000 µg"], "Taurine", "1000000 µg"),
        Example(["Creatine", "Serving size: 60 g"], "Creatine", "60 g"),
        // Rounded by less than a twentieth.
        Example(["Vitamin D3 2000 IU (52.5 µg)"], "Vitamin D3", "2000 IU"),
        Example(["Фолієва кислота", "400 мкг в 1 таблетці"], "Folic acid", "400 µg"),
        Example(["Rhodiola Rosea 500 mg"], "Rhodiola", "500 mg"),
        Example(["Ashwagandha 600 mg, including 30 mg withanolides"], "Ashwagandha", nil),
        Example(["Olej rybi 1000 mg, w tym Omega-3 300 mg"], "Omega-3", "300 mg"),
        Example(["Curcumin 500 mg, of which curcuminoids 475 mg"], "Curcumin", nil),
        // Fillers of the tablet are not what it is taken for.
        Example(
            ["Biotin", "5000 mcg per tablet", "Ingredients: biotin, cellulose, magnesium stearate"],
            "Biotin",
            "5000 µg"
        ),
        Example(
            ["Kwas foliowy", "400 µg w 1 tabletce", "Substancja: sole magnezowe kwasów tłuszczowych"],
            "Folic acid",
            "400 µg"
        ),
        Example(["Біотин", "1000 мкг в 1 таблетці", "стеарат магнію"], "Biotin", "1000 µg"),
        Example(["Ashwagandha KSM-66 600 mg"], "Ashwagandha", "600 mg"),
        Example(["Ashwagandha KSM-66", "300 mg per capsule"], "Ashwagandha", "300 mg"),
        Example(["Vitamin K2 MK-7 100 mcg"], "Vitamin K2", "100 µg"),
        Example(["Vitamin D3", "125 mcg (5,000 IU)"], "Vitamin D3", "5000 IU"),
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
        ["Serving size: 2 tablets", "Per tablet", "Vitamin C 400 mg"],
        ["Serving size: 2 tablets", "1 tablet", "Vitamin C 400 mg"],
        ["Witamina C", "Porcja dzienna: 2 kapsułki", "1 kapsułka | % RWS", "Witamina C 400 mg 500%"],
        ["Вітамін C", "Розмір порції: 2 таблетки", "1 таблетка | % ДНС", "Вітамін C 400 мг 500%"],
        ["Vitamin D3", "Serving size: 20 drops", "1 drop", "Vitamin D3 400 IU"],
        ["Vitamin D3 400 IU", "per drop", "Serving size 20 drops"],
        ["Porcja: 2 kapsułki", "W 1 kapsułce", "Cynk 10 mg"],
        ["Cynk", "Porcja: 2 kapsułki", "1 kaps.", "Cynk 10 mg"],
        ["Цинк", "Порція: 2 капсули", "1 капс.", "Цинк 10 мг"],
        ["Vitamin C", "Serving size: 1.5 tablets", "Vitamin C 500 mg per tablet"],
        ["Witamina C", "Porcja: 1,5 tabletki", "Witamina C 500 mg w 1 tabletce"],
        ["Вітамін C", "Порція: 1,5 таблетки", "Вітамін C 500 мг в 1 таблетці"],
        ["Creatine", "Serving size: 1.5 scoops", "5 g per scoop"],
        ["Vitamin C", "Vitamin C 1000 mg (ascorbic acid, 2 tablets)", "500 mg per tablet"],
        ["Magnesium 1200 mg (as magnesium citrate, 200 mg elemental)"],
        ["Magnesium 1200 mg (total weight of magnesium citrate)"],
        ["Vitamin E 400 IU 1000 mg"],
        ["Vitamin A 5000 IU 100 mg"],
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
        ["Ashwagandha", "w 100 gr", "Ashwagandha 400 mg"],
        ["Ашваганда", "на 100 гр", "Ашваганда 400 мг"],
        // The weight of the capsules without brackets around it.
        ["Kreatyna", "Porcja 4,8 g (4 kapsułki)"],
        ["Kreatyna", "Porcja: 4 kapsułki - 4,8 g"],
        ["Kreatyna", "Porcja: 4 kapsułki, 4,8 g"],
        ["Kreatyna", "Porcja: 4 kapsułki / 4,8 g"],
        ["Kreatyna", "Porcja 4,8 g", "120 kapsułek"],
        ["BCAA", "Porcja: 6 tabletek 9 g"],
        ["BCAA 6 tabletek 9 g"],
        ["Ashwagandha", "Porcja 1200 mg (2 kapsułki)"],
        // The pack, and one of several with the dose under the name.
        ["Creatine", "300 g"],
        ["Cytrynian magnezu", "1200 mg"],
        ["Ashwagandha", "300 mg", "Take 2 capsules daily"],
        // Nobody sells half a gram of it.
        ["Vitamin B12", "500 mg per capsule"],
        // Another product, which only contains or resembles the named substance.
        ["Quercetin", "with Vitamin C", "500 mg"],
        ["Glucosamine & Chondroitin", "1500 mg"],
        ["Glucosamine & Boswellia", "1500 mg"],
        ["Magnesium Orotate", "500 mg"],
        ["Calcium Phosphate", "600 mg"],
        ["Вітамін D3", "20 крапель", "Вітамін D3 400 МО/крапля"],
        ["Witamina D3", "20 kropel", "Witamina D3 400 j.m./kropla"],
        // Too much for one serving, and two strengths.
        ["Creatine", "Serving size: 61 g"],
        ["Vitamin D3 2000 IU (53 µg)"],
        ["Taurine 1.000.50 mg"],
        // A limit.
        ["Vitamin D3", "Max dose 4000 IU"],
    ])
    func leavesAnUnclearDoseEmpty(rows: [String]) throws {
        let label = try #require(read(rows))
        #expect(label.name != nil)
        #expect(label.amount == nil)
        #expect(label.unit == nil)
    }
}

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
    ])
    func unknownTitle(rows: [String]) {
        #expect(read(rows) == nil)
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
