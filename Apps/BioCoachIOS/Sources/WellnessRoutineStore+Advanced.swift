import BioCoachDomain
import BioCoachPersistence
import Foundation

extension WellnessRoutineStore {
    var todayBottleSizeMl: Int {
        snapshot.waterRoutine?.bottleAmountMillilitres ?? WaterRoutine.defaultBottleMillilitres
    }

    var todayBottleGoal: Int {
        snapshot.waterRoutine?.dailyBottleGoal ?? 2
    }

    var todayWaterGoalMl: Int {
        snapshot.waterRoutine?.dailyGoalMillilitres ?? (todayBottleSizeMl * todayBottleGoal)
    }

    func todayWaterLogs(on date: Date = Date(), calendar: Calendar = .current) -> [WaterIntakeLog] {
        snapshot.waterLogs
            .filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
            .sorted { $0.loggedAt > $1.loggedAt }
    }

    func todayEffectiveWaterMl(on date: Date = Date(), calendar: Calendar = .current) -> Int {
        todayWaterLogs(on: date, calendar: calendar)
            .reduce(0) { $0 + $1.effectiveHydrationMillilitres }
    }

    func todayBottlesCompleted(on date: Date = Date(), calendar: Calendar = .current) -> Double {
        Double(todayEffectiveWaterMl(on: date, calendar: calendar)) / Double(max(todayBottleSizeMl, 1))
    }

    @discardableResult
    func logOneBottle(at date: Date = Date()) async -> WaterIntakeLog? {
        do {
            if snapshot.waterRoutine == nil {
                _ = try await repository.configureWaterGoal(
                    bottleAmountMillilitres: WaterRoutine.defaultBottleMillilitres,
                    dailyBottleGoal: 2
                )
            }
            let log = try await repository.logConfiguredWater(at: date)
            await refresh()
            status = "Logged 1 bottle (\(log.amountMillilitres) mL)."
            return log
        } catch {
            status = "Could not log bottle."
            return nil
        }
    }

    @discardableResult
    func logBeverage(
        amountMillilitres: Int,
        kind: BeverageKind,
        at date: Date = Date()
    ) async -> WaterIntakeLog? {
        do {
            let log = try await repository.logBeverage(
                amountMillilitres: amountMillilitres,
                kind: kind,
                at: date
            )
            await refresh()
            let net = log.effectiveHydrationMillilitres
            status = "Logged \(log.amountMillilitres) mL \(kind.displayName) (\(net) mL net)."
            return log
        } catch {
            status = "Enter a beverage amount greater than zero."
            return nil
        }
    }

    @discardableResult
    func configureWaterGoal(bottleMl: Int, dailyBottles: Int) async -> WaterRoutine? {
        do {
            let updated = try await repository.configureWaterGoal(
                bottleAmountMillilitres: bottleMl,
                dailyBottleGoal: dailyBottles
            )
            await refresh()
            status = "Goal set: \(dailyBottles) × \(bottleMl) mL (\(updated.dailyGoalMillilitres) mL)."
            return updated
        } catch {
            status = "Enter a valid bottle size and daily bottle goal."
            return nil
        }
    }
}
