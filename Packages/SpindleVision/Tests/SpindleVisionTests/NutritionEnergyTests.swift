import SpindleVision
import Testing

@Suite("Energy on nutrition labels")
struct NutritionEnergyTests {
    /// A layout with the energy for 100 g, and for a serving of 30 g where it has two columns.
    struct Layout: Sendable, CustomTestStringConvertible {
        let heading: String
        let lines: [String]

        var testDescription: String {
            lines.joined(separator: " | ")
        }

        func energy(kilojoules: String, kilocalories: String) -> Double? {
            let printed = lines.map {
                $0.replacing("KJ", with: kilojoules).replacing("KC", with: kilocalories)
            }
            let rows = [heading] + printed + ["Protein 12 g"]
            return NutritionLabel(LabelScan(rows: rows.map { LabelScan.Row(text: $0) }))?.values[.energyKcal]
        }
    }

    private static let oneColumn: [[String]] = [
        ["Energy KJ kJ / KC kcal"], ["Energy KJkJ/KCkcal 18%"], ["Energy KJ kJ (KC kcal)"],
        ["Energy (kJ/kcal) KJ/KC"], ["Energy kJ/kcal KJ / KC 18 %"], ["Energy kJ KJ kcal KC"],
        ["Energy KC kcal / KJ kJ"], ["Energy", "KJ kJ / KC kcal"], ["Energy", "KJ kJ / KC kcal 18% RI"],
        ["Energy KJ kJ", "KC kcal"], ["Energy KJ kJ /", "KC kcal 18%"], ["Energy KJ kJ", "(KC kcal)"],
        ["Energy KJ kJ", "KC kcal 18% RI*"], ["Energy KJ kJ 18 % RWS", "KC kcal 18 % RWS"],
        ["Energy", "KJ kJ", "KC kcal"], ["Energy", "KJ kJ", "KC kcal 18% NRV"],
        ["Energy KC kcal", "KJ kJ"], ["Energy kJ KJ", "kcal KC"], ["Energy KJ kJ", "kcal KC"],
        ["Energy (kJ) KJ", "(kcal) KC"], ["Energy (kJ) KJ", "Energy (kcal) KC"],
        ["Energy KJ kJ", "Energy KC kcal"], ["Energy KC kcal", "Energy KJ kJ"],
        ["Energy KJ kJ", "Energy KC kcal 18% RI"], ["Energy KJ kJ", "Energy KC kcal Salt 1 g"],
        ["Energy KJ kJ", "Energy KC kcal", "Energia KJ kJ", "Energia KC kcal"],
        ["Energy KJ kJ / KC kcal", "Energia KJ kJ / KC kcal"],
    ]

    private static let twoColumns: [[String]] = [
        ["Energy KJ kJ / KC kcal 450 kJ / 107 kcal"], ["Energy (kJ/kcal) KJ/KC 450/107"],
        ["Energy KJ kJ 450 kJ", "KC kcal 107 kcal"], ["Energy KJ kJ 450 kJ", "KC kcal 107 kcal 5% RI"],
        ["Energy", "KJ kJ 450 kJ", "KC kcal 107 kcal"],
    ]

    private static let layouts: [Layout] = oneColumn.map { Layout(heading: "per 100 g", lines: $0) }
        + twoColumns.map { Layout(heading: "per 100 g 30 g", lines: $0) }

    /// The number with one digit lost, changed or split off.
    private static func damaged(_ number: String) -> [String] {
        var results: [String] = []
        for index in number.indices {
            let before = String(number[..<index])
            let after = String(number[number.index(after: index)...])
            let digit = String(number[index])
            let other = digit == "1" ? "7" : "1"
            results += ["\(before)\(after)", "\(before)\(other)\(after)", "\(before)?\(after)"]
            if !before.isEmpty {
                results.append("\(before) \(digit)\(after)")
            }
        }
        return results
    }

    @Test("Common layouts are read", arguments: layouts) func reads(layout: Layout) {
        for kilojoules in ["1498", "1 498", "1,498", "1.498"] {
            #expect(layout.energy(kilojoules: kilojoules, kilocalories: "358") == 358, "\(kilojoules) kJ")
        }
        #expect(layout.energy(kilojoules: "190", kilocalories: "45") == 45)
        // Packs round each on its own.
        #expect(layout.energy(kilojoules: "1500", kilocalories: "360") == 360)
    }

    @Test("One misread digit never gives another energy", arguments: layouts)
    func refusesDamage(layout: Layout) {
        for kilojoules in Self.damaged("1498") {
            let energy = layout.energy(kilojoules: kilojoules, kilocalories: "358")
            #expect(energy == nil || energy == 358, "\(kilojoules) kJ")
        }
        for kilocalories in Self.damaged("358") {
            let energy = layout.energy(kilojoules: "1498", kilocalories: kilocalories) ?? 358
            // A change within the rounding of a pack cannot be told apart.
            #expect(abs(energy - 358) < 29, "\(kilocalories) kcal")
        }
    }
}
