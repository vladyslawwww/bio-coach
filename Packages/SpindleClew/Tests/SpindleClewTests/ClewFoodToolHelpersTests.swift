import Foundation
import SpindleClew
import SpindleDomain
import Testing

@Suite("Food tool helpers from Clew")
struct ClewFoodToolHelpersTests {
    private let noon = Date(timeIntervalSince1970: 1_800_014_400)

    @Test("Food log days stay Gregorian under non-Gregorian calendars and DST gaps") func logDays() throws {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = try #require(TimeZone(identifier: "UTC"))
        let labels = try ClewFood.logDays(date: nil, days: .number(3), now: noon, calendar: buddhist)
            .map(\.label)
        #expect(labels == ["2027-01-15", "2027-01-14", "2027-01-13"])

        var warsaw = Calendar(identifier: .gregorian)
        warsaw.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
        let early = try #require(
            warsaw.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 2, minute: 30))
        )
        let acrossDST = try ClewFood.logDays(
            date: .string("2026-03-30"), days: .number(3), now: early, calendar: warsaw
        ).map(\.label)
        #expect(acrossDST == ["2026-03-30", "2026-03-29", "2026-03-28"])
        #expect(try ClewFood.logDays(date: nil, days: .number(0), now: noon, calendar: warsaw).count == 1)
        #expect(try ClewFood.logDays(date: nil, days: .number(40), now: noon, calendar: warsaw).count == 31)
    }

    @Test("Only a saved home-cooked dish can be updated with cook_dish") func dishToUpdate() throws {
        let facts = try FoodFacts(energyKcal: 120, proteinGrams: 10, carbsGrams: 10, fatGrams: 4)
        let pack = try Food(name: "Pack", barcodes: ["5901234123457"], facts: facts, origin: .label)
        let dish = try Food(name: "Stew", facts: facts, origin: .cooked)
        #expect(try ClewFood.dishToUpdate(nil, in: [pack, dish]) == nil)
        #expect(try ClewFood.dishToUpdate(.null, in: [pack, dish]) == nil)
        #expect(try ClewFood.dishToUpdate(.string(dish.id.uuidString), in: [pack, dish]) == dish.id)
        let notCooked = try #require(throws: ClewFood.Problem.self) {
            try ClewFood.dishToUpdate(.string(pack.id.uuidString), in: [pack, dish])
        }
        #expect(notCooked.message.contains("home-cooked"))
        for bad in [BYOKJSONValue.string("not-a-uuid"), .string(UUID().uuidString), .number(1)] {
            #expect(throws: ClewFood.Problem.self) {
                try ClewFood.dishToUpdate(bad, in: [pack, dish])
            }
        }
    }

    @Test("No-op food writes omit mutation and undo metadata") func actionRecord() {
        let changed = ClewFood.actionRecord(
            toolName: "change_food",
            title: "Renamed food",
            detail: "Stew",
            isEmptyChange: false,
            undoPayload: "undo_food_change:abc"
        )
        #expect(changed.isMutation)
        #expect(changed.undoPayload == "undo_food_change:abc")
        let noop = ClewFood.actionRecord(
            toolName: "change_food",
            title: "Renamed food",
            detail: "Stew",
            isEmptyChange: true,
            undoPayload: "undo_food_change:abc"
        )
        #expect(!noop.isMutation)
        #expect(noop.undoPayload == nil)
    }
}
