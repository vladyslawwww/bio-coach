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

    @Test("A change under one percent is steady, and exactly one percent is a change")
    func steadyThreshold() {
        #expect(sentence([100, 100.9]) == "Steady at about 100.5 kg over 2 sessions.")
        #expect(sentence([100, 101]) == "Up 1 kg over 2 sessions, from 100 kg to 101 kg.")
        #expect(sentence([0, 0]) == "Steady at about 0 kg over 2 sessions.")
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
            == "Up 500 kcal over 2 days, from 2,000 kcal to 2,501 kcal.")
        #expect(sentence([1000, 900.5], unit: "kcal", noun: "day")
            == "Down 100 kcal over 2 days, from 1,000 kcal to 901 kcal.")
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
