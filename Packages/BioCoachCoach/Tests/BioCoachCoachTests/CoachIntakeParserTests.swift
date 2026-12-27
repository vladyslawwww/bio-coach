import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

@Suite("Coach intake parsing")
struct CoachIntakeParserTests {
    @Test("AC-1: two configured bottles and a named scheduled supplement parse together")
    func parsesConfiguredBottleCountAndNamedSupplement() throws {
        let water = try WaterRoutine(bottleAmountMillilitres: 600)
        let schedule = try SupplementSchedule(
            name: "Creatine",
            amount: "1",
            unit: "scoop",
            scheduledMinuteOfDay: 480
        )
        let parsed = CoachIntakeParser.parse(
            "I drank two bottles of water and took creatine",
            waterRoutine: water,
            supplementSchedule: schedule,
            locale: Locale(identifier: "en_US"),
            now: Date(timeIntervalSince1970: 1_760_000_000)
        )

        #expect(parsed.handled)
        #expect(parsed.waterBottleCount == 2)
        #expect(parsed.customWaterAmountMillilitres == nil)
        #expect(parsed.supplementScheduleID == schedule.id)
        #expect(parsed.clarification == nil)
    }

    @Test("AC-1: water without a quantity asks only for its amount")
    func asksForUnspecifiedWaterAmount() throws {
        let schedule = try SupplementSchedule(
            name: "Creatine",
            amount: "1",
            unit: "scoop",
            scheduledMinuteOfDay: 480
        )
        let parsed = CoachIntakeParser.parse(
            "I drank some water and took creatine",
            waterRoutine: nil,
            supplementSchedule: schedule,
            locale: Locale(identifier: "en_US"),
            now: Date(timeIntervalSince1970: 1_760_000_000)
        )

        #expect(parsed.handled)
        #expect(parsed.waterBottleCount == 0)
        #expect(parsed.supplementScheduleID == schedule.id)
        #expect(parsed.clarification == "How much water should I log?")
    }

    @Test("AC-1: localized numeric quantities and units convert liters to millilitres")
    func parsesLocalizedLitres() {
        let parsed = CoachIntakeParser.parse(
            "Ho bevuto 1,5 litri d'acqua",
            waterRoutine: nil,
            supplementSchedule: nil,
            locale: Locale(identifier: "it_IT"),
            now: Date(timeIntervalSince1970: 1_760_000_000)
        )

        #expect(parsed.customWaterAmountMillilitres == 1500)
        #expect(parsed.clarification == nil)
    }

    @Test("The parser accepts its maximum water-log quantity")
    func parsesWaterQuantityAtLimit() {
        let parsed = CoachIntakeParser.parse(
            "I logged 20000 ml water",
            waterRoutine: nil,
            supplementSchedule: nil,
            locale: Locale(identifier: "en_US"),
            now: Date(timeIntervalSince1970: 1_760_000_000)
        )

        #expect(parsed.customWaterAmountMillilitres == 20000)
        #expect(parsed.clarification == nil)
    }

    @Test("AC-1: an unclear explicit date is the only requested clarification")
    func asksOnlyForUnclearDate() {
        let parsed = CoachIntakeParser.parse(
            "I drank 500 ml water on Monday",
            waterRoutine: nil,
            supplementSchedule: nil,
            locale: Locale(identifier: "en_US"),
            now: Date(timeIntervalSince1970: 1_760_000_000)
        )

        #expect(parsed.customWaterAmountMillilitres == 500)
        #expect(parsed.clarification == "Which date should I use?")
        #expect(parsed.dateNeedsClarification)
    }

    @Test("AC-1: ordinary Coach text and short item names do not become supplement reports")
    func ignoresNonIntakeAndSubstringItemMatches() throws {
        let shortScheduleName = try SupplementSchedule(
            name: "D",
            amount: "1",
            unit: "tablet",
            scheduledMinuteOfDay: 480
        )
        let unrelated = CoachIntakeParser.parse(
            "I took a break after training",
            waterRoutine: nil,
            supplementSchedule: shortScheduleName,
            locale: Locale(identifier: "en_US"),
            now: Date(timeIntervalSince1970: 1_760_000_000)
        )
        let waterOnly = try CoachIntakeParser.parse(
            "I drank two bottles of water during the day",
            waterRoutine: WaterRoutine(bottleAmountMillilitres: 500),
            supplementSchedule: shortScheduleName,
            locale: Locale(identifier: "en_US"),
            now: Date(timeIntervalSince1970: 1_760_000_000)
        )

        #expect(!unrelated.handled)
        #expect(waterOnly.waterBottleCount == 2)
        #expect(waterOnly.supplementScheduleID == nil)
    }
}
