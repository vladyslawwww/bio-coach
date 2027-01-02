import Foundation

/// Supplements the label parser knows by their English, Polish and Ukrainian names.
struct SupplementSubstance: Equatable, Sendable {
    let name: String
    /// Serving weight is the dose, as with creatine powder. For a capsule it is mostly filler.
    let isDosedByWeight: Bool

    /// Minerals are sold as salts, and a salt weighs several times more than the mineral in it.
    var isMineral: Bool {
        Self.minerals.contains(name)
    }

    private static let minerals: Set = [
        "Magnesium", "Zinc", "Iron", "Calcium", "Potassium", "Iodine", "Selenium", "Copper",
    ]

    struct Mention {
        let substance: SupplementSubstance
        let range: Range<String.Index>
    }

    /// Substances named in folded text, in order.
    static func mentions(in text: String) -> [Mention] {
        let named = known.flatMap { entry in
            LabelText.ranges(#"(?<!\p{L})(?:\#(entry.pattern))\p{L}*"#, in: text).compactMap { groups in
                groups[0].map { Mention(substance: entry.substance, range: $0) }
            }
        }
        let all = (named + vitamins(in: text)).sorted { $0.range.lowerBound < $1.range.lowerBound }
        return all.reduce(into: []) { kept, next in
            if let last = kept.last, last.range.overlaps(next.range) {
                return
            }
            kept.append(next)
        }
    }

    /// Any lettered vitamin, or its short code alone, such as "witamina D3", "вітамін С" or "B12".
    private static func vitamins(in text: String) -> [Mention] {
        let word = #"(?:(?<!\p{L})(?:vitamin|witamin|вітамін|вітамин|витамин)\p{L}*\.?\s?"#
        // B always has a number. Alone, "в" is the Ukrainian word for "in".
        let numbered = #"([bв])[- ]?(12|1|2|3|5|6|7|9)(?!\d)"#
        // Only D and K have forms. Any other number is the dose, as in "vitamin C 90 mg" or "vitamin D 2 000
        // IU".
        let form = #"([dдkк])(?:-?([123])(?!\d)| ([123])(?! ?[\d.,\p{L}μ]))"#
        let plain = #"([acdekадекс])(?!\p{L})"#
        let code = #"(?:([bв])-?(12|1|2|3|5|6|7|9)|([dд])-?([23])|([kк])-?([12]))(?![\p{L}\d])"#
        let pattern = "\(word)(?:\(numbered)|\(form)|\(plain))|(?<![\\p{L}\\d])\(code))"
        return LabelText.ranges(pattern, in: text).compactMap { groups in
            let captured = groups.dropFirst().compactMap { $0.map { String(text[$0]) } }
            guard let whole = groups[0], let letter = captured.first else { return nil }
            let number = captured.dropFirst().first ?? ""
            let latin = ["в": "B", "с": "C", "д": "D", "е": "E", "к": "K", "а": "A"][letter] ?? letter
                .uppercased()
            return Mention(
                substance: Self(name: "Vitamin \(latin)\(number)", isDosedByWeight: false),
                range: whole
            )
        }
    }

    private static let known: [(substance: Self, pattern: String)] = [
        ("Creatine", true, "creatin|kreatyn|креатин"),
        ("Whey protein", true, "whey|serwatk|сироватк"),
        ("Casein", true, "casein|kazein|казеїн|казеін"),
        ("Collagen", true, "collagen|kolagen|колаген"),
        ("BCAA", true, "bcaa"),
        ("EAA", true, "eaa"),
        ("Glutamine", true, "l-glutamin|glutamin|глутамін"),
        ("Citrulline", true, "l-citrullin|citrullin|cytrulin|цитрулін"),
        ("Psyllium", true, "psyllium|babka plesznik|псиліум"),
        ("Beta-alanine", true, "beta[- ]?alanin|бета[- ]?аланін"),
        ("Electrolytes", true, "electrolyt|elektrolit|електроліт"),
        ("Omega-3", false, "omega[- ]?3|омега[- ]?3"),
        ("Magnesium", false, "magnesium|magnez|магні|магни"),
        ("Zinc", false, "zinc|cynk|цинк"),
        ("Iron", false, "iron|zelaz|заліз"),
        ("Calcium", false, "calcium|wapn|кальці"),
        ("Potassium", false, "potassium|potas|калі"),
        ("Iodine", false, "iodine|jod(?!\\p{L})|йод"),
        ("Selenium", false, "selenium|selen|селен"),
        ("Copper", false, "copper|miedz(?!\\p{L})|miedzi|мідь"),
        ("Ashwagandha", false, "ashwagandh|ашваганд"),
        ("Rhodiola", false, "rhodiol|rozeniec|родіол"),
        ("Lion's mane", false, "lion.?s mane|soplowk|їжовик"),
        ("Curcumin", false, "curcumin|kurkumin|куркумін"),
        ("Caffeine", false, "caffein|kofein|кофеїн"),
        ("L-theanine", false, "l-theanin|theanin|teanin|l-teanin|теанін|l-теанін"),
        ("Melatonin", false, "melatonin|мелатонін"),
        ("L-tyrosine", false, "l-tyrosin|tyrosin|tyrozyn|l-tyrozyn|тирозин"),
        ("L-carnitine", false, "l-carnitin|carnitin|karnityn|l-karnityn|карнітин"),
        ("Taurine", false, "taurin|tauryn|таурин"),
        ("Biotin", false, "biotin|biotyn|біотин"),
        ("Folic acid", false, "folic acid|folat|kwas foliow|folian|фолієв|фолат"),
        ("Quercetin", false, "quercetin|kwercetyn|кверцетин"),
        ("Chondroitin", false, "chondroitin|chondroityn|хондроїтин"),
        ("MSM", false, "msm(?!\\p{L})|мсм(?!\\p{L})"),
        ("Hyaluronic acid", false, "hyaluron|hialuron|гіалурон"),
        ("Berberine", false, "berberin|berberyn|берберин"),
        ("Resveratrol", false, "resveratrol|resweratrol|ресвератрол"),
        ("Lutein", false, "lutein|лютеїн"),
        ("Inositol", false, "inositol|inozytol|інозитол"),
        ("Choline", false, "cholin(?!e?calcif)|холін"),
        ("Chromium", false, "chromium|chrom(?!\\p{L})|хром(?!\\p{L})"),
        ("Glucosamine", false, "glucosamin|glukozamin|глюкозамін"),
        ("Coenzyme Q10", false, "(?:co-?enzyme |koenzym |коензим )?q10|coq10"),
        ("NAC", false, "nac(?!\\p{L})|n-acetyl[oe]?[- ]*(?:l-)?c[iy]st|n-ацетил[- ]*(?:l-)?цист"),
        ("Probiotic", false, "probioti|probioty|пробіот"),
        ("Multivitamin", false, "multi-?vitamin|multi-?witamin|мультивітамін"),
    ].map { name, byWeight, pattern in
        (Self(name: name, isDosedByWeight: byWeight), LabelText.folded(pattern))
    }

    static let brands: [(name: String, pattern: String)] = [
        "OstroVit", "Olimp", "Trec", "KFD", "SFD", "Allnutrition", "Activlab", "Aliness", "ForMeds",
        "Pharmovit",
        "Now Foods", "Swanson", "Solgar", "Doctor's Best", "Optimum Nutrition", "Myprotein", "BioTechUSA",
        "Scitec Nutrition", "Life Extension", "Jarrow Formulas", "Thorne", "Nature Made", "Garden of Life",
        "California Gold Nutrition", "Sports Research", "Nordic Naturals", "Nutrend", "GymBeam", "Solaray",
        "Natrol",
        "Nature's Way", "Bulk", "Applied Nutrition", "Dymatize", "MuscleTech",
    ].map { name in
        let words = LabelText.folded(name).split(whereSeparator: { " '".contains($0) })
        return (name, #"(?<!\p{L})"# + words.joined(separator: #"[\s'’]?"#) + #"(?!\p{L})"#)
    }
}
