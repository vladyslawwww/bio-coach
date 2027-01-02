import SpindleVision
import Testing

@Suite("Supplement labels")
struct SupplementLabelTests {
    func read(_ rows: [String], tall: Int? = 0) -> SupplementLabel? {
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
        // On the front this is often the weight of the oil.
        Example(["Omega 3 500 mg"], "Omega-3", nil),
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
        // The amount and the serving are for the same volume or weight.
        Example(
            ["Vitamin D3", "Serving size: 1 mL", "Amount per 1 mL", "Vitamin D3 1000 IU"],
            "Vitamin D3",
            "1000 IU"
        ),
        Example(
            ["Witamina D3", "Porcja: 20 kropli (0,5 ml)", "Zawartość w 0,5 ml", "Witamina D3 1000 j.m."],
            "Vitamin D3",
            "1000 IU"
        ),
        Example(["Vitamin D3 1000 IU", "Serving size: 0.5 mL", "Net 30 ml"], "Vitamin D3", "1000 IU"),
        Example(["Creatine", "Serving size: 10 g", "Per 10 g", "Creatine 5 g"], "Creatine", "5 g"),
        // The omega-3 in the oil, not the oil.
        Example(
            ["Omega-3 1000 mg", "Fish oil 1000 mg", "Omega-3 350 mg", "EPA 180 mg", "DHA 120 mg"],
            "Omega-3",
            "350 mg"
        ),
        Example(
            ["Omega-3 1000 mg", "Serving size: 2 softgels", "Fish oil 2000 mg", "Omega-3 600 mg"],
            "Omega-3",
            "600 mg"
        ),
        Example(
            [
                "Collagen",
                "Serving size: 30 ml",
                "Per 30 ml",
                "Collagen 10 g",
                "Mix with 200 ml of cold water",
            ],
            "Collagen",
            "10 g"
        ),
        Example(
            ["Melatonin", "Serving size: 2 gummies", "Amount per two gummies", "Melatonin 4 mg"],
            "Melatonin",
            "4 mg"
        ),
        Example(["Liposomal Vitamin C 500 mg"], "Vitamin C", nil),
        Example(["Omega-3 250 mg", "DHA 250 mg"], "Omega-3", "250 mg"),
        Example(["Omega-3 320 mg", "180 mg EPA / 120 mg DHA"], "Omega-3", "320 mg"),
        Example(["Вітамін C", "500 мг в 1 таблетці", "60 порцій"], "Vitamin C", "500 mg"),
        Example(
            ["Creatine", "Serving size: 1 scoop (5 g)", "Per 5 grams", "Creatine 4.5 g"], "Creatine", "4.5 g"
        ),
        Example(["Magnez", "Porcja: 2 łyżeczki", "W 2 łyżeczkach", "Magnez 200 mg"], "Magnesium", "200 mg"),
        Example(["Omega-3 600 mg", "EPA 330 mg DHA 220 mg"], "Omega-3", "600 mg"),
        Example(["Food supplement with Vitamin C 80 mg"], "Vitamin C", "80 mg"),
    ]

    @Test("Reads the name and dose", arguments: examples)
    func readsTheNameAndDose(example: Example) throws {
        let label = try #require(read(example.rows))
        #expect(label.name == example.name)
        #expect(label.amount.map { "\($0) \(label.unit ?? "")" } == example.dose)
    }
}
