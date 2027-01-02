import SpindleVision
import Testing

/// Labels say how much to take in many ways. None of them may lend its dose to another quantity.
extension SupplementLabelTests {
    @Test("A dose for something else than what is taken stays empty", arguments: [
        ["Electrolytes", "10 sachets (45 g)"],
        ["Collagen", "10 sticks (50 g)"],
        ["Creatine", "12 sachets (60 g)"],
        ["Kolagen 10 saszetek (50 g)"],
        ["Колаген 10 саше (50 г)"],
        ["Witamina C 10 saszetek (20 g)"],
        ["Magnesium 10 sachets (40 g)"],
        ["Vitamin C 1 sachet (5 g)"],
        ["Магній 1 саше (4 г)"],
        ["Creatine", "Take 1 scoop in 200 ml of water", "Per 10 g", "Creatine 8 g"],
        ["Kolagen", "Spożywać 1 miarkę w 200 ml wody", "W 10 g", "Kolagen 8 g"],
        ["Колаген", "Вживати 1 мірну ложку в 200 мл води", "У 10 г", "Колаген 8 г"],
        ["Vitamin D3", "Take 1 drop each day", "Amount per 1 ml", "Vitamin D3 1000 IU"],
        ["Vitamin D3", "Each morning take 1 drop", "Amount per 1 ml", "Vitamin D3 1000 IU"],
        ["Witamina D3", "Przyjmować 1 kroplę każdego dnia", "W 1 ml", "Witamina D3 1000 j.m."],
        ["Вітамін D3", "Приймати 1 краплю кожного дня", "В 1 мл", "Вітамін D3 1000 МО"],
        ["Witamina D3", "Zalecane spożycie: 1 kropla", "Zawartość w 1 ml", "Witamina D3 1000 j.m."],
        ["Witamina D3", "Sposób użycia: 1 kropla", "Zawartość w 1 ml", "Witamina D3 1000 j.m."],
        ["Witamina D3", "Zalecane spożycie", "1 kropla", "W 1 ml", "Witamina D3 1000 j.m."],
        ["Вітамін D3", "Спосіб застосування: 1 крапля", "В 1 мл", "Вітамін D3 1000 МО"],
        ["Vitamin D3", "Directions: 1 drop", "Amount per 1 ml", "Vitamin D3 1000 IU"],
        ["Creatine", "Directions: 1 scoop", "Per 10 g", "Creatine 8 g"],
        ["Creatine", "Take 10 g creatine daily", "Per 5 g", "Creatine 4.5 g"],
        ["Creatine", "Take creatine 5 g daily", "Per 10 g", "Creatine 8 g"],
        ["Kreatyna", "Spożywać 10 g kreatyny dziennie", "W 5 g", "Kreatyna 4,5 g"],
        ["Креатин", "Приймати 10 г креатину на добу", "В 5 г", "Креатин 4,5 г"],
        ["Collagen", "Take 20 g collagen daily", "Per 10 g", "Collagen 9 g"],
        ["Ashwagandha", "Serving size: 500 mg", "Per 1 g", "Ashwagandha 500 mg"],
        ["Ashwagandha", "Porcja: 500 mg", "W 1 g", "Ashwagandha 500 mg"],
        ["Collagen", "Serving size: 2500 mg", "Per 5 g", "Collagen 4.5 g"],
        ["Магній", "Порція: 1 ч.л.", "В 2 ч.л.", "Магній 400 мг"],
        ["Магній", "Порція: 0,5 ч.л.", "В 1 ч.л.", "Магній 400 мг"],
        ["Мелатонін", "Спосіб застосування: півтаблетки перед сном", "В 1 таблетці", "Мелатонін 5 мг"],
        ["Witamina D3", "Porcja: 1 kr.", "W 1 ml", "Witamina D3 1000 j.m."],
        ["Creatine", "Serving size: 1 scoop", "Take 1 scoop twice daily", "10 g", "% DV", "Creatine 8 g"],
        ["Kolagen", "Porcja: 1 łyżka", "30 ml", "% RWS", "Kolagen 10 g"],
        ["Kreatyna", "Porcja: 5 g", "Zawartość w porcji dziennej: 10 g", "Kreatyna 8 g"],
        ["Creatine", "Serving size: 5 g", "Active ingredients (10 g)", "Creatine 8 g"],
        ["Креатин", "Порція: 5 г", "Склад (10 г)", "Креатин 8 г"],
        ["Creatine", "Serving size: 5 g", "5 g 10 g % RWS", "Creatine 8 g"],
        ["Creatine", "Serving size: 5 g", "Per 5 g 10 g", "Creatine 8 g"],
        ["Vitamin D3", "Serving size: 1 / 2 ml", "Amount per 2 ml", "Vitamin D3 1000 IU"],
        ["Omega-3 1000 mg", "EPA 300 mg / DHA 200 mg", "EPA 300 mg", "DHA 200 mg"],
    ])
    func directions(rows: [String]) throws {
        #expect(try #require(read(rows)).amount == nil)
    }

    @Test("A dose for what is taken is read", arguments: [
        (["Creatine", "Serving size: 1 scoop (5 g)", "Mix with 8 fl oz of water", "Creatine 5 g"], "5"),
        (["Vitamin D3", "Serving size: 1 drop", "Vitamin D3 2000 IU", "10 ml"], "2000"),
        (["Collagen", "1 sachet (10 g)", "30 sachets"], "10"),
        (
            [
                "Witamina D3",
                "Zalecane spożycie: 1 kropla dziennie",
                "Zawartość w 1 kropli",
                "Witamina D3 2000 j.m.",
            ],
            "2000"
        ),
        (["Магній", "Порція: 1 ч.л.", "В 1 ч.л.", "Магній 200 мг"], "200"),
        (["BCAA", "Serving size: 10 g", "Sugars: 0 g", "BCAA 8 g"], "8"),
        (["Omega-3 500 mg", "EPA 300 mg / DHA 200 mg", "EPA 300 mg", "DHA 200 mg"], "500"),
        (["Omega-3 500 mg", "EPA + DHA 500 mg"], "500"),
    ])
    func sameDirections(rows: [String], amount: String) throws {
        #expect(try #require(read(rows)).amount == amount)
    }
}
