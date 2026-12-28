import BioCoachDomain
import BioCoachPersistence
import Foundation

extension WellnessRoutineStore {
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
    func logQuickSupplement(name: String? = nil, at date: Date) async -> SupplementIntakeLog? {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let schedule = snapshot.activeSupplementSchedule {
            return await logActiveSupplement(schedule, requestedName: trimmed, at: date)
        }
        guard !trimmed.isEmpty else {
            status = "No supplement schedule yet. Tell Coach what you take."
            return nil
        }
        return await createAndLogSupplement(name: trimmed, at: date)
    }

    private func logActiveSupplement(
        _ schedule: SupplementSchedule,
        requestedName: String,
        at date: Date
    ) async -> SupplementIntakeLog? {
        if !requestedName.isEmpty, requestedName.lowercased() != schedule.name.lowercased() {
            status = "Active supplement schedule is \(schedule.name), not \(requestedName)."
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

    private func createAndLogSupplement(name: String, at date: Date) async -> SupplementIntakeLog? {
        do {
            let schedule = try SupplementSchedule(
                name: name,
                amount: "1",
                unit: "serving",
                scheduledMinuteOfDay: 480
            )
            try await repository.saveSupplementSchedule(schedule)
            return await logNewScheduleOrRollback(schedule, at: date)
        } catch {
            status = "Could not log supplement."
            return nil
        }
    }

    private func logNewScheduleOrRollback(
        _ schedule: SupplementSchedule,
        at date: Date
    ) async -> SupplementIntakeLog? {
        do {
            let log = try await repository.logScheduledSupplement(id: schedule.id, at: date)
            await refresh()
            status = "Logged \(log.scheduleName)."
            return log
        } catch {
            do { try await repository.deleteSupplementSchedule(id: schedule.id) } catch {}
            status = "Could not log supplement."
            return nil
        }
    }
}
