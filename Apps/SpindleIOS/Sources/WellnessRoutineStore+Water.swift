import Foundation
import SpindleDomain

extension WellnessRoutineStore {
    func waterLogs(on date: Date = Date(), calendar: Calendar = .current) -> [WaterIntakeLog] {
        snapshot.waterLogs
            .filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
            .sorted { $0.loggedAt > $1.loggedAt }
    }

    func effectiveWaterMl(on date: Date = Date(), calendar: Calendar = .current) -> Int {
        waterLogs(on: date, calendar: calendar).reduce(0) { $0 + $1.effectiveHydrationMillilitres }
    }

    func bottlesCompleted(on date: Date = Date(), calendar: Calendar = .current) -> Double {
        Double(effectiveWaterMl(on: date, calendar: calendar))
            / Double(snapshot.waterRoutine.bottleAmountMillilitres)
    }

    @discardableResult
    func logOneBottle(at date: Date = Date()) async -> WaterIntakeLog? {
        await change(
            failure: "Could not log bottle.",
            success: { "Logged 1 bottle (\($0.amountMillilitres) mL)." },
            { try $0.logBottle(at: date) }
        )
    }

    @discardableResult
    func logBeverage(
        amountMillilitres: Int,
        kind: BeverageKind,
        at date: Date = Date()
    ) async -> WaterIntakeLog? {
        await change(
            failure: "Enter a beverage amount greater than zero.",
            success: {
                "Logged \($0.amountMillilitres) mL \(kind.displayName) "
                    + "(\($0.effectiveHydrationMillilitres) mL net)."
            },
            { try $0.logDrink(millilitres: amountMillilitres, kind: kind, at: date) }
        )
    }

    @discardableResult
    func deleteWaterLog(id: UUID) async -> Bool {
        await change(
            failure: "Could not delete this water log.",
            success: { _ in "Water log deleted." },
            { $0.waterLogs.removeAll { $0.id == id } }
        ) != nil
    }

    @discardableResult
    func saveWaterRoutine(_ routine: WaterRoutine) async -> Bool {
        await change(
            failure: "Could not save the water goal.",
            success: { _ in
                "Goal set: \(routine.dailyBottleGoal) × \(routine.bottleAmountMillilitres) mL "
                    + "(\(routine.dailyGoalMillilitres) mL)."
            },
            { $0.waterRoutine = routine }
        ) != nil
    }

    @discardableResult
    func configureWaterGoal(bottleMl: Int, dailyBottles: Int) async -> WaterRoutine? {
        do {
            let routine = try WaterRoutine(bottleAmountMillilitres: bottleMl, dailyBottleGoal: dailyBottles)
            return await saveWaterRoutine(routine) ? routine : nil
        } catch { return nil }
    }
}
