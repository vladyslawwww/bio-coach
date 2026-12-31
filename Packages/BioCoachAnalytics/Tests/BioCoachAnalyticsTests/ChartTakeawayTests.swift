import BioCoachAnalytics
import Foundation
import Testing

@Suite("AC-4 chart takeaway sentences")
struct ChartTakeawayTests {
    private let locale = Locale(identifier: "en_US")

    private func sentence(_ values: [Double], unit: String = "kg", noun: String = "session") -> String? {
        ChartTakeaway.sentence(values: values, unit: unit, noun: noun, locale: locale)
    }

    @Test("Nothing to say without readings, and no trend from a single one")
    func sparseReadings() {
        #expect(sentence([]) == nil)
        #expect(sentence([.nan, .infinity]) == nil)
        #expect(sentence([82.5]) == "One session so far: 82.5 kg.")
    }

    @Test("A short series compares its first and last reading")
    func shortSeries() {
        #expect(sentence([80, 90, 84]) == "Up 4 kg over 3 sessions, from 80 kg to 84 kg.")
        #expect(sentence([84, 80]) == "Down 4 kg over 2 sessions, from 84 kg to 80 kg.")
    }

    @Test("A long series compares averages, so one unusual last reading does not decide the trend")
    func longSeriesIgnoresOutlier() {
        // First third averages 81, last third averages (90 + 90 + 60) / 3 = 80.
        let values: [Double] = [80, 81, 82, 85, 86, 87, 90, 90, 60]
        #expect(sentence(values) == "Down 1 kg: recent sessions average 80 kg, earlier ones 81 kg.")
    }

    @Test("Six readings are the first to use averages")
    func averagingBoundary() {
        #expect(sentence([10, 10, 10, 10, 20]) == "Up 10 kg over 5 sessions, from 10 kg to 20 kg.")
        #expect(sentence([10, 10, 10, 10, 10, 20])
            == "Up 5 kg: recent sessions average 15 kg, earlier ones 10 kg.")
    }

    @Test("A change under half a percent is steady, and exactly half a percent is a change")
    func steadyThreshold() {
        #expect(sentence([100, 100.4]) == "Steady at about 100.2 kg over 2 sessions.")
        #expect(sentence([100, 100.5]) == "Up 0.5 kg over 2 sessions, from 100 kg to 100.5 kg.")
        #expect(sentence([60, 60.3]) == "Up 0.3 kg over 2 sessions, from 60 kg to 60.3 kg.")
        #expect(sentence([120, 120.6]) == "Up 0.6 kg over 2 sessions, from 120 kg to 120.6 kg.")
        #expect(sentence([0, 0]) == "Steady at about 0 kg over 2 sessions.")
    }

    @Test("A change too small to show is never reported as up or down by zero")
    func changeThatRoundsAway() {
        #expect(sentence([1, 1.04]) == "Steady at about 1 kg over 2 sessions.")
        let mood = Array(repeating: 3.0, count: 89) + [4]
        #expect(sentence(mood, unit: "/5", noun: "day") ==
            "No clear trend over 90 days, between 3/5 and 4/5.")
    }

    @Test("Readings that swing and return are not called steady")
    func swings() {
        #expect(sentence([100, 40, 100]) == "No clear trend over 3 sessions, between 40 kg and 100 kg.")
        #expect(sentence([80, 80, 120, 120, 80, 80])
            == "No clear trend over 6 sessions, between 80 kg and 120 kg.")
        // A spread of exactly five percent of the average still counts as steady.
        #expect(sentence([39, 41, 41, 39]) == "Steady at about 40 kg over 4 sessions.")
        #expect(sentence([-2, -4]) == "Down 2 kg over 2 sessions, from -2 kg to -4 kg.")
    }

    @Test("One set or step is singular")
    func singularUnits() {
        #expect(sentence([1], unit: "sets", noun: "week") == "One week so far: 1 set.")
        #expect(sentence([4, 5], unit: "sets", noun: "week") ==
            "Up 1 set over 2 weeks, from 4 sets to 5 sets.")
        #expect(sentence([1], unit: "g", noun: "day") == "One day so far: 1 g.")
    }

    @Test("Numbers follow the reader's locale")
    func localizedNumbers() {
        let polish = ChartTakeaway.sentence(
            values: [80, 81.5], unit: "kg", noun: "week", locale: Locale(identifier: "pl_PL")
        )
        #expect(polish == "Up 1,5 kg over 2 weeks, from 80 kg to 81,5 kg.")
    }

    @Test("Percentages change by points and rating scales keep their suffix")
    func unitWording() {
        #expect(sentence([20, 18.5], unit: "%", noun: "reading")
            == "Down 1.5 points over 2 readings, from 20% to 18.5%.")
        #expect(sentence([2, 4], unit: "/5", noun: "day") == "Up 2 over 2 days, from 2/5 to 4/5.")
        #expect(sentence([50, 60], unit: "", noun: "day") == "Up 10 over 2 days, from 50 to 60.")
    }

    @Test("Large values drop decimals")
    func largeValues() {
        #expect(sentence([2000.4, 2500.6], unit: "kcal", noun: "day")
            == "Up 501 kcal over 2 days, from 2,000 kcal to 2,501 kcal.")
        #expect(sentence([1000, 900.5], unit: "kcal", noun: "day")
            == "Down 99 kcal over 2 days, from 1,000 kcal to 901 kcal.")
    }

    @Test("A single reading uses the same units and rounding as the sentence")
    func singleReading() {
        let locale = Locale(identifier: "en_US")
        #expect(ChartTakeaway.reading(82.44, unit: "kg", locale: locale) == "82.4 kg")
        #expect(ChartTakeaway.reading(-1000.4, unit: "kcal", locale: locale) == "-1,000 kcal")
        #expect(ChartTakeaway.reading(999.96, unit: "%", locale: locale) == "1,000%")
        #expect(ChartTakeaway.reading(4, unit: "/5", locale: locale) == "4/5")
    }
}
