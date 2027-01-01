import Foundation
import SpindleDomain
import Testing

@Suite("Water, caffeine and supplement records")
struct WellnessRoutineSnapshotTests {
    private let noon = Date(timeIntervalSince1970: 1_772_366_400)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func supplement(
        _ name: String, minute: Int = 480, slot: SupplementTimingSlot = .morning
    ) throws -> SupplementSchedule {
        try SupplementSchedule(
            name: name, amount: "5", unit: "g", scheduledMinuteOfDay: minute, timingSlot: slot
        )
    }

    @Test("A bottle logs the amount of the user's own bottle")
    func logsBottle() throws {
        var records = try WellnessRoutineSnapshot(
            waterRoutine: WaterRoutine(bottleAmountMillilitres: 600, dailyBottleGoal: 3)
        )
        let bottle = try records.logBottle(at: noon)
        let tea = try records.logDrink(millilitres: 200, kind: .tea, at: noon)
        #expect(bottle.amountMillilitres == 600)
        #expect(bottle.beverageKind == .water)
        #expect(tea.beverageKind == .tea)
        #expect(records.waterLogs == [bottle, tea])
        #expect(throws: DomainValidationError.nonPositiveAmount(0)) {
            _ = try records.logDrink(millilitres: 0, kind: .water, at: noon)
        }
        #expect(records.waterLogs.count == 2)
    }

    @Test("The same tap saved twice logs one bottle")
    func sameTapTwice() throws {
        var records = WellnessRoutineSnapshot()
        let tap = UUID()
        let first = try records.logBottle(id: tap, at: noon)
        let again = try records.logBottle(id: tap, at: noon + 60)
        #expect(first.id == tap)
        #expect(again == first)
        #expect(records.waterLogs == [first])
        _ = try records.logBottle(at: noon)
        #expect(records.waterLogs.count == 2)
    }

    @Test("The goal is the bottle times the number of bottles, inside sensible limits")
    func waterGoal() throws {
        #expect(WaterRoutine.standard.dailyGoalMillilitres == 1500)
        #expect(try WaterRoutine(bottleAmountMillilitres: 10000, dailyBottleGoal: 100)
            .dailyGoalMillilitres == 1_000_000)
        #expect(try WaterRoutine(bottleAmountMillilitres: 1, dailyBottleGoal: 1).dailyGoalMillilitres == 1)
        for (bottle, goal) in [(0, 1), (10001, 1), (500, 0), (500, 101)] {
            #expect(throws: DomainValidationError.self) {
                _ = try WaterRoutine(bottleAmountMillilitres: bottle, dailyBottleGoal: goal)
            }
        }
        let damaged = Data(#"{"bottleAmountMillilitres":750,"dailyBottleGoal":0}"#.utf8)
        #expect(throws: DomainValidationError.self) {
            _ = try JSONDecoder().decode(WaterRoutine.self, from: damaged)
        }
    }

    @Test("Caffeine stays oldest first, and saving a serving twice keeps one")
    func caffeine() throws {
        let later = try CaffeineIntakeLog(milligrams: 80, source: .preWorkout, loggedAt: noon)
        let earlier = try CaffeineIntakeLog(
            milligrams: 120, source: .v60Filter, loggedAt: noon.addingTimeInterval(-3600)
        )
        var records = WellnessRoutineSnapshot()
        records.saveCaffeine(later)
        records.saveCaffeine(earlier)
        records.saveCaffeine(later)
        #expect(records.caffeineLogs == [earlier, later])
        records.removeCaffeine(id: earlier.id)
        #expect(records.caffeineLogs == [later])
    }

    @Test("Supplements follow the day: slot, then time, then name")
    func supplementOrder() throws {
        let zinc = try supplement("Zinc")
        let creatine = try supplement("Creatine")
        let early = try supplement("Omega 3", minute: 420)
        let night = try supplement("Magnesium", minute: 300, slot: .evening)
        var records = WellnessRoutineSnapshot(supplements: [night, zinc])
        records.saveSupplement(creatine)
        records.saveSupplement(early)
        #expect(records.supplements.map(\.name) == ["Omega 3", "Creatine", "Zinc", "Magnesium"])
        records.removeSupplement(id: zinc.id)
        #expect(records.supplements.map(\.name) == ["Omega 3", "Creatine", "Magnesium"])
    }

    @Test("Logging what is due skips other slots and anything already taken that day")
    func dueSupplements() throws {
        let zinc = try supplement("Zinc")
        let creatine = try supplement("Creatine")
        let night = try supplement("Magnesium", slot: .evening)
        var records = WellnessRoutineSnapshot(supplements: [zinc, creatine, night])
        _ = try records.logSupplement(id: creatine.id, at: noon.addingTimeInterval(-86400))
        _ = try records.logSupplement(id: zinc.id, at: noon)
        let logged = try records.logDueSupplements(in: [.morning], on: noon, calendar: calendar)
        #expect(logged.map(\.scheduleName) == ["Creatine"])
        #expect(records.supplementLogs.count == 3)
        #expect(try records.logDueSupplements(in: [.morning], on: noon, calendar: calendar).isEmpty)
        #expect(throws: DomainValidationError.supplementScheduleNotConfigured) {
            _ = try records.logSupplement(id: UUID(), at: noon)
        }
    }
}
