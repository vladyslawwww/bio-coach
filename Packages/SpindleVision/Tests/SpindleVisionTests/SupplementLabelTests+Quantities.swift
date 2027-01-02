import SpindleVision
import Testing

/// Every quantity of the product on a label, wherever and however it is written, has to be one serving.
extension SupplementLabelTests {
    @Test("An amount for another quantity than the serving is no dose", arguments: [
        ["Melatonin 60 tablets (18 g)"],
        ["Caffeine 60 capsules (30 g)"],
        ["Ashwagandha 60 kapsułek (36 g)"],
        ["Вітамін C 60 таблеток (60 г)"],
        ["Melatonin 60 tablets (18000 mg)"],
        ["Creatine", "60 capsules (54 g)"],
        ["Креатин", "60 капсул (54 г)"],
        ["BCAA", "60 tabletek (60 g)"],
        ["Creatine", "30 sachets (30 g)"],
        ["Collagen", "30 sticks (60 g)"],
        ["Ashwagandha 60 capsules, 36 g"],
        ["Magnesium", "Serving size: 1 capsule (0.5 g)", "2 capsules", "% DV", "Magnesium 400 mg"],
        ["Magnez", "Porcja: 1 kapsułka (0,5 g)", "2 kapsułki", "% RWS", "Magnez 400 mg"],
        ["Магній", "Порція: 1 капсула (0,5 г)", "2 капсули", "% ДНС", "Магній 400 мг"],
        ["Melatonin", "Serving size: one capsule", "2 capsules", "Melatonin 4 mg"],
        ["Collagen", "Serving size: 15 ml", "30 ml", "Collagen 10 g"],
        ["Kolagen", "Porcja: 15 ml", "30 ml", "% RWS", "Kolagen 10 g"],
        ["Creatine", "Serving size: 5 g", "10 g", "Creatine 8 g"],
        ["Kreatyna", "Porcja: 5 g", "10 g", "% RWS", "Kreatyna 8 g"],
        ["Vitamin D3", "Serving size: 0.5 ml", "Amount per serving (1 ml)", "Vitamin D3 1000 IU"],
        ["Witamina D3", "Porcja: 0,5 ml", "Zawartość w porcji (1 ml)", "Witamina D3 1000 j.m."],
        ["Вітамін D3", "Порція: 0,5 мл", "На порцію (1 мл)", "Вітамін D3 1000 МО"],
        ["Vitamin C", "Serving size: 1 capsule", "Amount per serving (2 capsules)", "Vitamin C 500 mg"],
        ["Creatine", "Serving size: 5 g", "Amount per serving (10 g)", "Creatine 8 g"],
        ["Magnesium", "Serving size: 1 capsule (0.5 g)", "Values for 2 capsules", "Magnesium 400 mg"],
        ["Magnez", "Porcja: 1 kapsułka", "Wartość dla 2 kapsułek", "Magnez 400 mg"],
        ["Магній", "Порція: 1 капсула", "Для 2 капсул", "Магній 400 мг"],
        ["Collagen", "Serving size: 30 ml", "Values for 15 ml", "Collagen 5 g"],
        ["Vitamin C", "Serving size: 2 capsules", "1 capsule", "2 capsules", "Vitamin C 500 mg"],
        ["Witamina C", "Porcja: 2 kapsułki", "1 kapsułka", "2 kapsułki", "Witamina C 500 mg"],
        ["Collagen", "Take 30 ml in a glass of water", "Amount per 15 ml", "Collagen 5 g"],
        ["Collagen", "Take 30 ml in 1 glass of water", "Amount per 15 ml", "Collagen 5 g"],
        ["Collagen", "Take 30 ml in a single dose", "Amount per 15 ml", "Collagen 5 g"],
        ["Kolagen", "Spożywać 30 ml w 1 szklance wody", "W 15 ml", "Kolagen 5 g"],
        ["Колаген", "Вживати 30 мл в 1 склянці води", "У 15 мл", "Колаген 5 г"],
        ["Vitamin D3", "Serving size", "1 drop", "Amount per 1 ml", "Vitamin D3 1000 IU"],
        ["Collagen", "Serving size", "30 ml", "Amount per 15 ml", "Collagen 5 g"],
        ["Creatine", "Serving size", "5 g", "Amount per 10 g", "Creatine 8 g"],
        ["Magnesium", "Serving size", "1 capsule (0.5 g)", "Amount per 2 capsules", "Magnesium 400 mg"],
        ["Magnesium", "Serving size: half a teaspoon", "Amount per 1 teaspoon", "Magnesium 200 mg"],
        ["Magnesium", "Serving size: one half teaspoon", "Amount per 1 teaspoon", "Magnesium 200 mg"],
        ["Magnesium", "Serving size: quarter teaspoon", "Amount per 1 teaspoon", "Magnesium 200 mg"],
        ["Magnez", "Porcja: pół łyżeczki", "W 1 łyżeczce", "Magnez 200 mg"],
        ["Магній", "Порція: пів чайної ложки", "В 1 чайній ложці", "Магній 200 мг"],
        ["Vitamin D3", "Serving size: ½ ml", "Amount per 1 ml", "Vitamin D3 1000 IU"],
        ["Creatine", "Serving size: ½ scoop", "Per 10 g", "Creatine 8 g"],
        ["Vitamin D3", "Serving size: 2 ml", "Amount per 1/2 ml", "Vitamin D3 1000 IU"],
        ["Vitamin D3", "Serving size: 1/2 ml", "Amount per 2 ml", "Vitamin D3 1000 IU"],
        ["Collagen", "Serving size: 1 fl oz", "Amount per 15 ml", "Collagen 5 g"],
        ["Creatine", "Serving size: 1 oz", "Per 10 g", "Creatine 8 g"],
        // At most 60 g, less than 100 ml and at most 12 pieces may be a serving. More is the pack.
        ["Creatine", "Serving size: 5 g", "60 g", "Creatine 4 g"],
        ["Magnesium", "Serving size: 2 capsules", "12 capsules", "Magnesium 400 mg"],
        ["Omega-3 1000 mg", "1 softgel", "2 softgels", "EPA 180 mg 360 mg", "DHA 120 mg 240 mg"],
        ["Omega-3 1000 mg", "EPA 180 mg (360 mg)", "DHA 120 mg (240 mg)"],
    ])
    func otherQuantity(rows: [String]) throws {
        #expect(try #require(read(rows)).amount == nil)
    }

    @Test("One serving written in several ways is one serving", arguments: [
        (["Vitamin D3", "Serving size: 1/2 ml", "Amount per 0.5 ml", "Vitamin D3 1000 IU"], "1000"),
        (["Vitamin D3", "Serving size: 1 ½ ml", "Amount per 1.5 ml", "Vitamin D3 1000 IU"], "1000"),
        (["Magnez", "Porcja: pół łyżeczki", "W 1/2 łyżeczki", "Magnez 200 mg"], "200"),
        (["Vitamin D3", "Serving size: 1 ml", "Amount per serving (1 ml)", "Vitamin D3 1000 IU"], "1000"),
        (["Collagen", "Serving size", "30 ml", "Amount per 30 ml", "Collagen 10 g"], "10"),
        (["Kolagen", "Spożywać 30 ml w 1 szklance wody", "W 30 ml", "Kolagen 10 g"], "10"),
        (["Creatine", "Serving size: 1 scoop (5 g)", "Amount per scoop", "Creatine 4.5 g"], "4.5"),
        (["Creatine", "Serving size: 1 scoop (5 g)", "1 scoop provides 4.5 g creatine"], "4.5"),
        (["Magnesium", "Serving size: 2 capsules", "Values for 2 capsules", "Magnesium 400 mg"], "400"),
        (["Magnesium", "Serving size: 2 capsules (1.2 g)", "2 capsules", "% DV", "Magnesium 400 mg"], "400"),
        (["Melatonin 5 mg", "60 tablets", "Take 1 tablet before bed"], "5"),
        (["Collagen", "Serving size: 1 fl oz (30 ml)", "Amount per 30 ml", "Collagen 10 g"], "10"),
        (["Vitamin C 1000 mg, 60 tablets"], "1000"),
        (["Creatine", "5 g", "1 scoop (5 g)", "300 g"], "5"),
        (["Vitamin D3 2000 IU", "30 ml"], "2000"),
        (["Creatine", "Serving size: 5 g", "61 g", "Creatine 4 g"], "4"),
        (["Collagen", "Serving size: 50 ml", "Collagen 10 g", "500 ml"], "10"),
        (["Magnesium", "Serving size: 2 capsules", "13 capsules", "Magnesium 400 mg"], "400"),
        (["N-Acetyl-L-Cysteine 600 mg"], "600"),
        (["N-acetylo-L-cysteina 600 mg"], "600"),
    ])
    func sameQuantity(rows: [String], amount: String) throws {
        #expect(try #require(read(rows)).amount == amount)
    }

    @Test("Another acetylated substance is not NAC", arguments: [
        ["N-Acetyl L-Carnitine", "L-Carnitine 500 mg"],
        ["N-Acetyl L-Tyrosine", "350 mg per capsule"],
        ["N-Acetyl Glucosamine", "Glucosamine 750 mg"],
        ["N-Acetyl-L-Methionine", "500 mg"],
    ])
    func acetylated(rows: [String]) {
        #expect(read(rows)?.name != "NAC")
    }

    @Test("A herb named with its own amount is the product, even beside a vitamin")
    func herbBesideVitamin() {
        #expect(read(["Ginseng", "Vitamin C 80 mg", "Ginseng 300 mg, Vitamin C 80 mg"], tall: nil) == nil)
    }
}
