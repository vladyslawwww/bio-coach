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
        if !trimmed.isEmpty {
            if let matched = snapshot.allSupplements.first(where: {
                $0.name.caseInsensitiveCompare(trimmed) == .orderedSame
            }) {
                return await logExistingSupplement(matched, at: date)
            }
            return await createAndLogSupplement(name: trimmed, at: date)
        }
        if let schedule = snapshot.activeSupplementSchedule ?? snapshot.allSupplements.first {
            return await logExistingSupplement(schedule, at: date)
        }
        status = "No supplement schedule yet. Tell Coach what you take."
        return nil
    }

    private func logExistingSupplement(
        _ schedule: SupplementSchedule,
        at date: Date
    ) async -> SupplementIntakeLog? {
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
            let log = try await repository.saveAndLogSupplementSchedule(schedule, at: date)
            await refresh()
            status = "Logged \(log.scheduleName)."
            return log
        } catch {
            status = "Could not log supplement."
            return nil
        }
    }
}
