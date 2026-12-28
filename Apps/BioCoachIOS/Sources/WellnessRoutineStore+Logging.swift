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

    @discardableResult
    func logQuickSupplement(name: String? = nil, at date: Date) async -> SupplementIntakeLog? {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let schedule = snapshot.activeSupplementSchedule {
            if !trimmed.isEmpty, trimmed.lowercased() != schedule.name.lowercased() {
                status = "Active supplement schedule is \(schedule.name), not \(trimmed)."
                return nil
            }
            do {
                let log = try await repository.logScheduledSupplement(id: schedule.id, at: date)
                await refresh()
                status = "Logged \(log.scheduleName)."
                return log
            } catch {
                status = "Could not log the scheduled supplement."
                return nil
            }
        }
        guard !trimmed.isEmpty else {
            status = "No supplement schedule yet. Tell Coach what you take."
            return nil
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
            return log
        } catch {
            status = "Could not log supplement."
            return nil
        }
    }
}
