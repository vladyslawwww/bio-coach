import SpindleVision
import Testing

@Suite("Nutrition labels")
struct NutritionLabelTests {
    func read(_ rows: [String]) -> NutritionLabel? {
        NutritionLabel(LabelScan(rows: rows.map { LabelScan.Row(text: $0) }))
    }

    private static let bread: [NutritionLabel.Field: Double] = [
        .energyKcal: 358, .fat: 1.2, .saturates: 0.3, .carbs: 71, .sugars: 3, .fiber: 4, .protein: 12,
        .salt: 0.5,
    ]

    @Test("Reads the table in the languages on the shelf", arguments: [
        [
            "Wartość odżywcza w 100 g produktu", "Wartość energetyczna 1500 kJ / 358 kcal", "Tłuszcz 1,2 g",
            "w tym kwasy tłuszczowe nasycone 0,3 g", "Węglowodany 71 g", "w tym cukry 3,0 g", "Błonnik 4 g",
            "Białko 12 g", "Sól 0,50 g", "Masa netto 500 g",
        ],
        [
            "Nutrition information per 100 g", "Energy 1500kJ/358kcal", "Fat 1.2g", "of which saturates 0.3g",
            "Carbohydrate 71g", "of which sugars 3g", "Fibre 4g", "Protein 12g", "Salt 0.5g",
        ],
        [
            "Поживна цінність на 100 г", "Енергетична цінність, кДж/ккал 1500/358", "Жири, г 1,2",
            "з них насичені, г 0,3", "Вуглеводи, г 71", "з них цукри, г 3", "Клітковина, г 4", "Білки, г 12",
            "Сіль, г 0,5",
        ],
        [
            "Durchschnittliche Nährwerte je 100 g", "Energie 1500 kJ 358 kcal", "Fett 1,2 g",
            "davon gesättigte Fettsäuren 0,3 g", "Kohlenhydrate 71 g", "davon Zucker 3 g",
            "Ballaststoffe 4 g", "Eiweiß 12 g", "Salz 0,5 g",
        ],
    ])
    func readsTable(rows: [String]) throws {
        let label = try #require(read(rows))
        #expect(label.basis == .grams)
        #expect(label.values == Self.bread)
    }

    @Test("Reads a list printed as running text") func runningText() throws {
        let label = try #require(read([
            "Składniki: mleko, białko mleka. Wartość odżywcza w 100 ml: wartość energetyczna",
            "190 kJ/45 kcal, tłuszcz 1,5 g, w tym kwasy tłuszczowe nasycone 1 g, węglowodany 4,8 g, w tym",
            "cukry 4,8 g, białko 3,2 g, sól 0,1 g. Przechowywać w lodówce.",
        ]))
        #expect(label.basis == .milliliters)
        #expect(label.values == [
            .energyKcal: 45, .fat: 1.5, .saturates: 1, .carbs: 4.8, .sugars: 4.8, .protein: 3.2, .salt: 0.1,
        ])
    }

    @Test("Finds the heading for 100 g however it is worded", arguments: [
        ["100 g", "Energia 358 kcal"],
        ["Masa netto 500 g", "w 100 g:", "Energia 358 kcal"],
        ["Nutrition", "Typical values 100 g", "Energy 358 kcal"],
        ["Wartość odżywcza w przeliczeniu na 100 g", "Energia 358 kcal"],
        ["w 100 g", "%RWS", "Energia 358 kcal"],
        ["Typical values 100g contains", "Energy 1500kJ/358kcal"],
        ["100 g produktu zawiera", "Energia 358 kcal"],
        ["Przechowywać w suchym miejscu", "100 g", "Energia 358 kcal"],
        ["Поживна та енергетична цінність на 100 г:", "Енергія 358 ккал"],
        ["Wartość energetyczna i odżywcza w 100 g", "Energia 1500 kJ / 358 kcal"],
        ["100 g enthalten durchschnittlich", "Energie 358 kcal"],
        ["100 г продукту містить", "Енергетична цінність 358 ккал"],
        ["Opakowanie zawiera 10 porcji po 30 g", "Wartość odżywcza w 100 g", "Energia 358 kcal"],
    ])
    func findsHeading(rows: [String]) throws {
        #expect(try #require(read(rows)).values == [.energyKcal: 358])
    }

    @Test("Reads running text that states energy last", arguments: [
        [
            "Харчова цінність в 100 г продукту:",
            "білки – 12 г, жири – 1,2 г, вуглеводи – 71 г, енергетична цінність 358 ккал",
        ],
        [
            "Склад: молоко, білки молока. Поживна та енергетична цінність 100 г: білки 12 г,",
            "жири 1,2 г, вуглеводи 71 г. Енергетична цінність 358 ккал",
        ],
    ])
    func energyLast(rows: [String]) throws {
        let label = try #require(read(rows))
        #expect(label.values == [.energyKcal: 358, .protein: 12, .fat: 1.2, .carbs: 71])
    }

    @Test("Stops where the numbers are for something else", arguments: [
        ["Per serving (25 g)", "Fibre 2 g"],
        ["Porcja 25 g", "Błonnik 2 g"],
        ["(25 g)", "Błonnik 2 g"],
        ["w 100 ml", "Błonnik 2 g"],
        ["Each 1 / 2 pack", "Fibre 2 g"],
        ["As prepared per 100 g", "Fibre 2 g"],
        ["Salt", "per 100 g", "Fibre 2 g"],
        ["Salt", "100 g"],
        ["100 g", "Fibre 2 g"],
        ["100 ml", "Fibre 2 g"],
        ["100 g Fibre 2 g"],
        ["As prepared 100 g", "Fibre 2 g"],
        ["Po przygotowaniu (100 ml)", "Błonnik 2 g"],
        ["Per 100 g | Per 100 ml", "Fibre 2 g"],
        ["Salt", "30 g drink"],
        ["Sól 1 g. Na porcję: błonnik 2 g"],
        ["Per 30 g", "Fibre 2 g"],
        ["w 30 g", "Błonnik 2 g"],
        ["je 30 g", "Ballaststoffe 2 g"],
        ["pro 30 g", "Ballaststoffe 2 g"],
        ["na 30 g", "Błonnik 2 g"],
        ["Wartość odżywcza w 30 g:", "Błonnik 2 g"],
        ["Typical values 30 g", "Fibre 2 g"],
        ["30 g contains", "Fibre 2 g"],
        ["Salt 1 g. Per 30 g: Fibre 2 g"],
        ["Fibre", "Per 30 g"],
        ["Sól", "Masa netto 80 g"],
        ["Salt", "Net weight 50 g"],
        ["Salt", "Pack contains 50 g"],
        ["Salt", "Package contains 50 g"],
        ["Sól", "Masa netto:", "80 g"],
        ["Sól. Masa netto 80 g"],
        ["Salt. Pack contains 50 g"],
        ["Salt. Package contains 50 g"],
    ])
    func stopsAtTheNextTable(rows: [String]) throws {
        let label = try #require(read(["w 100 g", "Energia 358 kcal", "Białko", "12 g"] + rows))
        #expect(label.values == [.energyKcal: 358, .protein: 12])
    }

    @Test("Goes on past what is part of a nutrient") func goesOn() throws {
        let label = try #require(read([
            "w 100 g", "Energia 4 kJ / 1 kcal", "Węglowodany 5 g", "w tym cukry 3 g", "Fibre 4 g",
        ]))
        #expect(label.values == [.energyKcal: 1, .carbs: 5, .sugars: 3, .fiber: 4])
    }
}

extension NutritionLabelTests {
    @Test("Takes the column for 100 g, wherever it stands", arguments: [
        ["w 100 g porcja 30 g %RWS*", "Energia 1500 kJ 358 kcal 450 kJ 107 kcal 5%", "Białko 12 g 3,6 g 7%"],
        ["Serving (30 g) 100 g", "Energy 450 kJ/107 kcal 1500 kJ/358 kcal", "Protein 3.6 g 12 g"],
        ["Porcja (30 g) 100 g", "Energia 107 kcal 358 kcal", "Białko (g) 3,6 12"],
        [
            "Typical values Per 100g Per 30g serving",
            "Energy 1500kJ/358kcal 450kJ/107kcal",
            "Protein 12g 3.6g",
        ],
        ["100 g 30 g", "Energia kJ 1500 kcal 358 kJ 450 kcal 107", "Proteine (g) 12 3,6"],
    ])
    func takesTheRightColumn(rows: [String]) throws {
        let label = try #require(read(rows))
        #expect(label.values == [.energyKcal: 358, .protein: 12])
    }

    @Test("Without a column per 100 there is nothing to read", arguments: [
        ["Serving size 30 g", "Energy 107 kcal", "Fat 1 g"],
        ["w 100 g", "Tłuszcz 1,2 g"],
        ["Czekolada mleczna", "Masa netto 100 g"],
        ["Wartość odżywcza w porcji 25 g", "Energia 540 kJ / 130 kcal", "Tłuszcz 7 g", "Masa netto 100 g"],
        ["Nutrition per bar", "Energy 130 kcal", "Fat 7 g", "Net weight 100 g"],
        ["Zawiera 30 g orzechów w 100 g", "Na porcję", "Energia 130 kcal"],
        ["Nutrition per bar (40 g)", "Energy 200 kcal", "Fat 10 g", "Protein 8 g", "100 g ℮"],
        ["100 g ℮", "Nutrition per bar (40 g)", "Energy 200 kcal", "Fat 10 g"],
        ["Nutrition per bar", "Energy 130 kcal", "Fat 7 g", "100 g"],
        ["100 g", "Nutrition information", "Energy 200 kcal", "Fat 10 g"],
        ["Mleczna czekolada 100 g", "Wartość odżywcza w 1 batonie (40 g)", "Energia 200 kcal"],
        ["Mleczna czekolada 100 g", "Energia 200 kcal", "Tłuszcz 10 g"],
        ["Nettofüllmenge 100 g", "Nährwerte pro Riegel (40 g)", "Energie 200 kcal", "Fett 10 g"],
        ["Nettofüllmenge 100 g", "Energie 200 kcal", "Fett 10 g"],
        ["Inhalt 100 g", "pro Riegel (40 g)", "Energie 200 kcal"],
        ["Per biscuit (12 g)", "Energy 60 kcal", "Fat 3 g", "Pack contains 100 g"],
        ["Na 1 ciastko", "Energia 60 kcal", "Tłuszcz 3 g", "Zawartość 100 g"],
        ["Each serving (30 g) contains", "Energy 120 kcal", "Fat 5 g", "Per 100 g: Energy 400 kcal"],
        [
            "Wartość odżywcza w porcji (masa 30 g)",
            "Energia 120 kcal",
            "Tłuszcz 5 g",
            "w 100 g: energia 400 kcal",
        ],
        ["Only 99 kcal per 100 g", "Each serving (30 g) contains", "Energy 30 kcal", "Fat 1 g"],
        [
            "Each bar (40 g) contains",
            "Energy 200 kcal 10%",
            "Fat 10 g",
            "Typical values per 100 g: Energy 500 kcal",
        ],
        ["Ein Snack", "Energie 200 kcal", "Fett 10 g", "Nährwerte pro 100 g", "Energie 500 kcal"],
        ["Each bar contains", "Energy 200 kcal", "Fat 10 g", "Typical values per 100 g"],
        ["1 baton zawiera", "Energia 200 kcal", "Tłuszcz 10 g", "w 100 g"],
        ["1 Riegel enthält", "Energie 200 kcal", "Fett 10 g", "pro 100 g"],
        ["Харчова цінність 1 батончика", "Енергетична цінність 200 ккал", "Жири 10 г", "на 100 г"],
        ["Tafel à 100 g", "Energie 200 kcal", "Fett 10 g"],
        ["Nutrition per bar (40 g)", "100 g", "Energy 200 kcal", "Fat 10 g"],
        [
            "Each ½ pack contains", "Energy 1800kJ 430kcal 22%", "Fat 20g 29%", "Saturates 7.1g 36%",
            "of an adult's reference intake", "Typical values (as sold) per 100g: 1030kJ/245kcal",
        ],
        ["Each 1/2 pack contains", "Energy 430kcal", "Fat 20g", "Typical values per 100g"],
        ["Half a pizza contains", "Energy 570kcal", "Fat 22g", "Typical values per 100g"],
        ["2 biscuits contain", "Energy 140kcal", "Fat 6g", "Typical values per 100g"],
        ["2 biscuits", "Energy 140kcal", "Fat 6g", "Typical values per 100g: 2000kJ/480kcal"],
        ["Nährwerte pro 1/2 Packung", "Energie 430 kcal", "Fett 20 g", "pro 100 g: 1030 kJ / 245 kcal"],
        ["2 ciastka zawierają", "Energia 140 kcal", "Tłuszcz 6 g", "Wartość odżywcza w 100 g"],
        ["Energy", "1800kJ", "430kcal", "Fat 20g", "per 100g: 1030kJ/245kcal"],
        ["Mleczna czekolada 100 g", "Wartość odżywcza w batonie", "Energia 200 kcal", "w 100 g"],
        ["Nutrition per bar (40 g)", "100 g Energy 200 kcal", "Fat 10 g"],
        ["Energia 358 kcal", "Wartości podano w 100 g produktu"],
        ["Значення в батончику", "Енергія 200 ккал", "Жири 10 г", "Поживна цінність на 100 г"],
        ["Each 1 / 2 pack", "Energy 430 kcal", "Fat 20 g", "Typical values per 100 g"],
        ["100 g", "Each 1 / 2 pack", "Energy 430 kcal", "Fat 20 g"],
        ["Energy per half pack 430 kcal", "Fat 20 g", "Typical values per 100 g"],
        ["per 100 g", "Energy per half pack 430 kcal", "Fat 20 g"],
        ["2 biscuits", "Energy 140 kcal", "Fat 6 g", "Typical values per 100 g:", "kJ 2000", "kcal 480"],
        ["Typical values per 0.100 g", "Energy 358 kcal", "Protein 12 g"],
        ["w 0,100 g", "Energia 358 kcal"],
        [],
    ])
    func refusesOtherText(rows: [String]) {
        #expect(read(rows) == nil)
    }

    @Test("A number that is unclear or cannot be true is left out", arguments: [
        // Two numbers under one heading, or one number for two.
        ["Tłuszcz 1,2 g 0,4 g"],
        // A lost decimal comma.
        ["Tłuszcz 120 g"],
        ["Tłuszcz 12 g", "kwasy nasycone 33 g"],
        ["Tłuszcz 60 g", "Węglowodany 60 g"],
        // Two different statements.
        ["Tłuszcz 1,2 g", "Fat 12 g"],
        ["Tłuszcz"],
        ["Sól", "Białko 12 g 3 g"],
        ["Tłuszcz śladowe ilości"],
        ["Białko 12 5 g"],
        ["Fat <0.1 g", "Salt < 0,01 g", "Białko mniej niż 0,5 g", "Węglowodany -5 g"],
        ["w tym kwasy jednonienasycone 0,5 g", "Witamina C 0,012 g"],
    ])
    func leavesUnclearNumbersOut(rows: [String]) throws {
        let label = try #require(read(["w 100 g", "Energia 358 kcal"] + rows))
        #expect(label.values == [.energyKcal: 358])
    }

    @Test("A number is read whole, with the unit that belongs to it", arguments: [
        (["100 g", "Energie 1’498 kJ", "Eiweiß 12 g"], [.energyKcal: 358, .protein: 12]),
        (["100 g", "Energie (kJ/kcal) 1'498/358", "Eiweiß 12 g"], [.energyKcal: 358, .protein: 12]),
        (["Portion 30 g 100 g", "Energie 107 kcal 358 kcal", "Fett (g) 4–8"], [.energyKcal: 358]),
        (["100 g", "Energia kJ 250 kcal 60"], [.energyKcal: 60]),
        (["100 g", "Energia (kJ) 1498"], [.energyKcal: 358]),
        (["100 g", "Energy 80 kJ / 191 kcal", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy (kJ/kcal) 80/191", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 1498 kJ / 35 8 kcal", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energia kJ 80 kcal 191", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 1500 kJ / 332 kcal", "Białko 12 g"], [.energyKcal: 332, .protein: 12]),
        (["100 g", "Energy 1500 kJ / 331 kcal", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 12 kJ / 1 kcal"], [.energyKcal: 1]),
        (["100 g", "Energy 1,498 kJ / 35 8 kcal", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 1,498 kJ / 358 kcal"], [.energyKcal: 358]),
        (["100 g", "Energy 1.498 kJ"], [.energyKcal: 358]),
        (["100 g", "Energy kJ 1,498 kcal 358"], [.energyKcal: 358]),
        (["100 g", "Energy (kJ/kcal) 1,498/358"], [.energyKcal: 358]),
        (["100 g", "Energy 35 8 kcal", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy kcal 35 8", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy kJ 14 98", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy (kJ/kcal) 148/35 8", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy (kJ/kcal) 1498/358 18%"], [.energyKcal: 358]),
        (["100 g", "Energy kJ 1498 kcal 358 18 %"], [.energyKcal: 358]),
        (["100 g", "Energy kcal 35 8,5", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 149 kJ", "358 kcal", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy", "149 kJ", "358 kcal", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 35 kcal", "1498 kJ", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 149 kJ", "? kcal", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 149 kJ", "358 kcal 18% RI*", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energia", "149 kJ", "358 kcal 18 % RWS", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 149 kJ", "358 kcal of which", "Białko 12 g"], [.protein: 12]),
        (
            ["100 g", "Energy 1500 kJ 18% RI", "360 kcal 18% RI", "Białko 12 g"],
            [.energyKcal: 360, .protein: 12]
        ),
        (["100 g", "Energy", "1500 kJ / 360 kcal 18% RI", "Białko 12 g"], [.energyKcal: 360, .protein: 12]),
        (["100 g", "Energy 358 kcal", "RI of an adult: 8400 kJ / 2000 kcal"], [.energyKcal: 358]),
        (["100 g", "Energy", "149 kJ", "? kcal", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 1500 kJ", "kcal 360", "Białko 12 g"], [.energyKcal: 360, .protein: 12]),
        (["100 g", "Energy kJ 1500", "360 kcal", "Białko 12 g"], [.energyKcal: 360, .protein: 12]),
        (["100 g", "Energy kJ 149", "kcal 358", "Białko 12 g"], [.protein: 12]),
        (["100 g", "Energy 1500 kJ", "360 kcal", "Białko 12 g"], [.energyKcal: 360, .protein: 12]),
        (["100 g", "Energy", "1500 kJ /", "360 kcal Białko 12 g"], [.energyKcal: 360, .protein: 12]),
        (["100 g 30 g", "Energy 1500 kJ 450 kJ", "360 kcal 108 kcal"], [.energyKcal: 360]),
        (["100 g", "Energy 1498 kJ", "Białko 12 g", "358 kcal"], [.energyKcal: 358, .protein: 12]),
        (["Serving (30 g) 100 g", "Energy (kJ/kcal) 450/107 1,498/358"], [.energyKcal: 358]),
        (["Serving (30 g) 100 g", "Energy (kJ/kcal) 450/107 1.498/358"], [.energyKcal: 358]),
        (["Serving (30 g) 100 g", "Energy (kJ/kcal) 450/107 1 498/358"], [.energyKcal: 358]),
        (["100 ml 30 ml", "Energy (kJ/kcal) 190 / 45 57 / 14"], [.energyKcal: 45]),
        (["100 ml 20 ml", "Energy (kJ/kcal) 190/45 38,0/9"], [.energyKcal: 45]),
        (["100 ml", "Energy (kJ/kcal) 190/45 2,3%"], [.energyKcal: 45]),
        (["100 ml", "Energy (kJ/kcal) 190/45 2.3 %"], [.energyKcal: 45]),
        (["100 ml", "Energy kJ 190 kcal 46 2,3%"], [.energyKcal: 46]),
        (["100 g", "Energy 14?8 k) kJ / 358 kcal", "Białko 12 g"], [.protein: 12]),
        (["per 100 g", "100 g", "Energy 358 kcal"], [.energyKcal: 358]),
        (["100 ml", "Energy 440 kcal", "Carbohydrate 110 g"], [.energyKcal: 440, .carbs: 110]),
        (["100 ml", "Energy 440 kcal", "Carbohydrate 146 g"], [.energyKcal: 440]),
        (["100 g", "Energy (kJ/kcal) 8/1.9", "Fat 0 g <1%"], [.energyKcal: 1.9, .fat: 0]),
        (["100 g", "Energy −57 kcal", "Białko - 12 g"], [.protein: 12]),
        (["100 g", "Energie 350-380 kcal", "Eiweiß 12 g", "Fett 4 – 8 g"], [.protein: 12]),
    ] as [([String], [NutritionLabel.Field: Double])])
    func wholeNumbers(rows: [String], expected: [NutritionLabel.Field: Double]) throws {
        #expect(try #require(read(rows)).values == expected)
    }

    @Test("Kilojoules are enough, and a photo too unsure to read is ignored") func energyAndConfidence() {
        #expect(read(["100 g", "Energia 1 498 kJ", "Sól 0 g"])?.values == [.energyKcal: 358, .salt: 0])
        let unsure = LabelScan(rows: [
            .init(text: "100 g"), .init(text: "Energia 358 kcal"), .init(text: "Sól 9 g", confidence: 0.2),
        ])
        #expect(NutritionLabel(unsure)?.values == [.energyKcal: 358])
    }
}
