import BioCoachDomain
import BioCoachPersistence
import Foundation

extension WellnessRoutineStore {
    func logWater(at date: Date) async {
        guard snapshot.waterRoutine != nil else {
            status = "Set a bottle amount to use this quick action."
            return
        }
        do {
            let log = try await repository.logConfiguredWater(at: date)
            await refresh()
            status = "Logged \(log.amountMillilitres) mL water."
        } catch {
            status = "Could not log water."
        }
    }

    @discardableResult
    func logCustomWater(amountMillilitres: Int, at date: Date) async -> Bool {
        do {
            let log = try await repository.logCustomWater(amountMillilitres: amountMillilitres, at: date)
            await refresh()
            status = "Logged \(log.amountMillilitres) mL water."
            return true
        } catch {
            status = "Enter a water amount greater than zero."
            return false
        }
    }

    func logSupplement(at date: Date) async {
        guard let schedule = snapshot.activeSupplementSchedule else {
            status = "Add a supplement schedule to use this quick action."
            return
        }
        do {
            let log = try await repository.logScheduledSupplement(id: schedule.id, at: date)
            await refresh()
            status = "Logged \(log.scheduleName)."
        } catch {
            status = "Could not log the scheduled supplement."
        }
    }
}
