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
    func logQuickWater(at date: Date) async -> Bool {
        do {
            let log: WaterIntakeLog = if snapshot.waterRoutine != nil {
                try await repository.logConfiguredWater(at: date)
            } else {
                try await repository.logCustomWater(amountMillilitres: 250, at: date)
            }
            await refresh()
            status = "Logged \(log.amountMillilitres) mL water."
            return true
        } catch {
            status = "Could not log water."
            return false
        }
    }

    func logCustomWater(amountMillilitres: Int, at date: Date) async {
        do {
            let log = try await repository.logCustomWater(amountMillilitres: amountMillilitres, at: date)
            await refresh()
            status = "Logged \(log.amountMillilitres) mL water."
        } catch {
            status = "Enter a water amount greater than zero."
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

    @discardableResult
    func logQuickSupplement(name: String? = nil, at date: Date) async -> Bool {
        if let schedule = snapshot.activeSupplementSchedule {
            do {
                let log = try await repository.logScheduledSupplement(id: schedule.id, at: date)
                await refresh()
                status = "Logged \(log.scheduleName)."
                return true
            } catch {
                status = "Could not log the scheduled supplement."
                return false
            }
        }
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else {
            status = "No supplement schedule yet. Tell Coach what you take."
            return false
        }
        do {
            let schedule = try SupplementSchedule(
                name: trimmed,
                amount: "1",
                unit: "serving",
                scheduledMinuteOfDay: 480
            )
            try await repository.saveSupplementSchedule(schedule)
            let log = try await repository.logScheduledSupplement(id: schedule.id, at: date)
            await refresh()
            status = "Logged \(log.scheduleName)."
            return true
        } catch {
            status = "Could not log supplement."
            return false
        }
    }
}
