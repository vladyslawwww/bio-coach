import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Wellness Stack & Beverage Hydration Persistence")
struct WellnessStackAndHydrationTests {
    @Test("Logs beverages with hydration factors and preserves bottle size when updating daily goal")
    func beverageAndDailyGoalPersistence() async throws {
        let repo = WellnessRoutineRepository(file: nil)
        let timestamp = Date(timeIntervalSince1970: 1_735_300_000)

        try await repo.saveWaterRoutine(WaterRoutine(
            bottleAmountMillilitres: 600,
            dailyGoalMillilitres: 2400
        ))
        let updated = try await repo.updateDailyWaterGoal(millilitres: 3200)
        #expect(updated.bottleAmountMillilitres == 600)
        #expect(updated.dailyGoalMillilitres == 3200)

        let coffee = try await repo.logBeverage(amountMillilitres: 250, kind: .coffee, at: timestamp)
        let electrolytes = try await repo.logBeverage(
            amountMillilitres: 500,
            kind: .electrolytes,
            at: timestamp
        )
        let snap = try await repo.snapshot()
        #expect(snap.waterLogs.count == 2)
        #expect(coffee.effectiveHydrationMillilitres == 200)
        #expect(electrolytes.effectiveHydrationMillilitres == 550)
    }

    @Test("Multi-supplement stack CRUD, batch Take All Due idempotency, and legacy write preservation")
    func multiSupplementStackAndTakeAllDue() async throws {
        let repo = WellnessRoutineRepository(file: nil)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = Date(timeIntervalSince1970: 1_735_300_000)

        let creatine = try SupplementSchedule(
            name: "Creatine",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 480,
            timingSlot: .morning
        )
        let magnesium = try SupplementSchedule(
            name: "Magnesium",
            amount: "400",
            unit: "mg",
            scheduledMinuteOfDay: 1290,
            timingSlot: .evening
        )

        try await repo.saveSupplementStackItem(creatine)
        try await repo.saveSupplementStackItem(magnesium)

        // Legacy water log must preserve the multi-supplement stack.
        _ = try await repo.logCustomWater(amountMillilitres: 300, at: day)
        let afterWater = try await repo.snapshot()
        #expect(afterWater.allSupplements.count == 2)

        let firstBatch = try await repo.logAllDueSupplements(on: day, calendar: calendar)
        #expect(firstBatch.count == 2)

        // Calling Take All Due again on the same day is a safe no-op.
        let secondBatch = try await repo.logAllDueSupplements(on: day, calendar: calendar)
        #expect(secondBatch.isEmpty)

        // Deleting the active schedule promotes the next item cleanly.
        try await repo.deleteSupplementStackItem(id: creatine.id)
        let afterDelete = try await repo.snapshot()
        #expect(afterDelete.allSupplements.map(\.name) == ["Magnesium"])
        #expect(afterDelete.activeSupplementSchedule?.id == magnesium.id)
    }

    @Test("Bottle-based water goal and caffeine log persistence survive round trips")
    func bottleGoalAndCaffeinePersistence() async throws {
        let repo = WellnessRoutineRepository(file: nil)
        let timestamp = Date(timeIntervalSince1970: 1_735_300_000)

        let routine = try await repo.configureWaterGoal(bottleAmountMillilitres: 750, dailyBottleGoal: 2)
        #expect(routine.dailyBottleGoal == 2)
        #expect(routine.dailyGoalMillilitres == 1500)

        let policy = try CaffeinePolicy(dailyLimitMg: 300, cutoffMinuteOfDay: 840)
        try await repo.saveCaffeinePolicy(policy)
        let espresso = try await repo.logCaffeine(
            milligrams: 130,
            source: .doubleEspresso,
            customSourceLabel: nil,
            loggedAt: timestamp,
            notes: "Morning focus"
        )
        let snap = try await repo.snapshot()
        #expect(snap.allCaffeineLogs.count == 1)
        #expect(snap.effectiveCaffeinePolicy.dailyLimitMg == 300)

        try await repo.deleteCaffeineLog(id: espresso.id)
        #expect(try await repo.snapshot().allCaffeineLogs.isEmpty)

        try await repo.restoreCaffeineLog(espresso)
        #expect(try await repo.snapshot().allCaffeineLogs.count == 1)
    }

    @Test("Slot-scoped due supplement logging filters slots and prevents concurrent double-logging")
    func scopedDueSupplementsAreAtomicAndSlotFiltered() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-scoped-supps-\(UUID().uuidString)")
        let file = dir.appending(path: "wellness.json")
        defer { try? FileManager.default.removeItem(at: dir) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = Date(timeIntervalSince1970: 1_735_300_000)

        let repoA = WellnessRoutineRepository(file: file)
        let repoB = WellnessRoutineRepository(file: file)
        let morningSupp = try SupplementSchedule(
            name: "Creatine",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 480,
            timingSlot: .morning
        )
        let eveningSupp = try SupplementSchedule(
            name: "Magnesium",
            amount: "400",
            unit: "mg",
            scheduledMinuteOfDay: 1290,
            timingSlot: .evening
        )
        try await repoA.saveSupplementStackItem(morningSupp)
        try await repoA.saveSupplementStackItem(eveningSupp)

        let cal = calendar
        async let first = repoA.logDueSupplements(for: [.morning, .withMeal], on: day, calendar: cal)
        async let second = repoB.logDueSupplements(for: [.morning, .withMeal], on: day, calendar: cal)
        let (loggedA, loggedB) = try await (first, second)
        #expect(loggedA.count + loggedB.count == 1)
        let snap = try await repoA.snapshot()
        #expect(snap.supplementLogs.count == 1)
        #expect(snap.supplementLogs[0].scheduleID == morningSupp.id)
    }
}
