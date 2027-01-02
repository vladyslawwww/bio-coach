import SpindleVision
import Testing

extension SupplementLabelTests {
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
        // The amount is for another volume, weight or number of pieces than the serving.
        ["Vitamin D3", "Serving size: 0.5 mL", "Amount per 1 mL", "Vitamin D3 1000 IU"],
        ["Witamina D3", "Porcja: 0,5 ml", "Zawartość w 1 ml", "Witamina D3 1000 j.m."],
        ["Вітамін D3", "Порція: 0,5 мл", "В 1 мл", "Вітамін D3 1000 МО"],
        ["Vitamin D3", "Serving size: 0.5 mL", "Vitamin D3 1000 IU/ml"],
        ["Vitamin D3", "Take 10 drops daily", "Amount per 1 ml", "Vitamin D3 1000 IU"],
        ["Creatine", "Serving size: 5 g", "Per 10 g", "Creatine 8 g"],
        ["Melatonin", "Serving size: 2 gummies", "Each gummy contains 2.5 mg", "Melatonin 2.5 mg"],
        ["Melatonina", "Porcja: 2 żelki", "1 żelka zawiera 2,5 mg", "Melatonina 2,5 mg"],
        ["Collagen", "Serving size: 30 ml", "Per 15 ml", "Collagen 5 g"],
        ["Vitamin D3", "Serving size: 0.5 milliliters", "Amount per 1 milliliter", "Vitamin D3 1000 IU"],
        ["Kolagen", "Porcja: 30 ml", "15 ml zawiera", "Kolagen 5 g"],
        ["Melatonin", "Serving size: 3 gummies", "Amount per 2 gummies", "Melatonin 2 mg"],
        ["Melatonina", "Porcja: trzy żelki", "W 2 żelkach", "Melatonina 2 mg"],
        ["Мелатонін", "Порція: 3 капсули", "У двох капсулах", "Мелатонін 2 мг"],
        ["Vitamin D3", "Serving size: 1 drop", "Amount per 1 ml", "Vitamin D3 1000 IU"],
        ["Witamina D3", "Porcja: 1 kropla", "Zawartość w 1 ml", "Witamina D3 1000 j.m."],
        ["Вітамін D3", "Порція: 1 крапля", "В 1 мл", "Вітамін D3 1000 МО"],
        ["Creatine", "Serving size: 1 scoop", "Per 10 g", "Creatine 8 g"],
        ["Magnesium", "Serving size: 1 capsule (0.5 g)", "Amount per 2 capsules", "Magnesium 400 mg"],
        ["Melatonin", "Serving size: one gummy", "Amount per 2 gummies", "Melatonin 4 mg"],
        ["Melatonina", "Porcja: jedna kapsułka", "W 2 kapsułkach", "Melatonina 4 mg"],
        ["Мелатонін", "Порція: одна капсула", "У 2 капсулах", "Мелатонін 4 мг"],
        ["Melatonina", "Porcja: 2 żelki", "1 żelek zawiera", "Melatonina 2,5 mg"],
        ["Magnesium", "Serving size: 2 teaspoons", "Amount per 1 teaspoon", "Magnesium 200 mg"],
        ["Magnez", "Porcja: 2 łyżeczki", "W 1 łyżeczce", "Magnez 200 mg"],
        ["Магній", "Порція: 2 чайні ложки", "В 1 чайній ложці", "Магній 200 мг"],
        ["Magnesium", "Serving size: 2 pumps", "Amount per 1 pump", "Magnesium 200 mg"],
        ["Collagen", "Serving size: 30 ml liquid", "Amount per 15 ml", "Collagen 5 g"],
        ["Kolagen", "Porcja: 30 ml płynu", "W 15 ml", "Kolagen 5 g"],
        ["Collagen", "Serving size: 30 ml", "15 ml", "Collagen 5 g"],
        ["Collagen", "Take 30 ml with water", "Amount per 15 ml", "Collagen 5 g"],
        ["Колаген", "Порція: 30 мл з водою", "У 15 мл", "Колаген 5 г"],
        ["Creatine", "Serving size: 5 g", "Per 10 grams", "Creatine 8 g"],
        ["Kreatyna", "Porcja: 5 g", "W 10 gramach", "Kreatyna 8 g"],
        ["Креатин", "Порція: 5 г", "10 г містить", "Креатин 8 г"],
        // The whole oil.
        ["Omega-3 1000 mg", "Vitamin E 12 mg", "Fish oil 2000 mg", "EPA 360 mg", "DHA 240 mg"],
        ["Omega-3 1000 mg", "180 mg EPA / 120 mg DHA"],
        ["Omega-3 1000 mg", "DHA 110 mg"],
        ["Omega-3 1000 mg", "Tłuszcz rybi 1000 mg", "DHA 110 mg"],
        [
            "Serving size: 2 softgels",
            "Omega-3 1000 mg",
            "Fish oil 1000 mg per softgel",
            "Omega-3 300 mg per softgel",
        ],
        ["Serving size: 2 softgels", "Omega-3 1000 mg", "Per softgel", "Fish oil 1000 mg", "Omega-3 300 mg"],
        ["Omega-3 1000 mg", "Cod liver oil 1000 mg"],
        ["Omega-3", "1000 mg", "Tran 1000 mg"],
        ["Omega-3 1000 mg", "Omega-3 1000 mg", "Ingredients: fish oil, gelatin"],
        ["Omega-3 1000 mg", "Serving size: 1 capsule", "Fish oil 1000 mg", "EPA 180 mg", "DHA 120 mg"],
        ["Omega-3", "1000 mg", "Olej rybi 1000 mg", "EPA 180 mg", "DHA 120 mg"],
        ["Омега-3 1000 мг", "Риб'ячий жир 1000 мг"],
        ["Omega-3 1000 mg", "Omega-3 1000 mg", "Fish oil 1 g"],
        ["Omega-3 1000 mg", "EPA 180 mg", "DHA 120 mg"],
        ["Omega-3 300 mg", "EPA 360 mg", "DHA 240 mg"],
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
