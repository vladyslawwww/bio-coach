import BioCoachDomain
import BioCoachPersistence
import Foundation

extension WellnessRoutineStore {
    func todayTakenSupplementIDs(on date: Date = Date(), calendar: Calendar = .current) -> Set<UUID> {
        Set(
            snapshot.supplementLogs
                .filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
                .map(\.scheduleID)
        )
    }

    func todayCaffeineLogs(on date: Date = Date(), calendar: Calendar = .current) -> [CaffeineIntakeLog] {
        snapshot.allCaffeineLogs
            .filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
            .sorted { $0.loggedAt > $1.loggedAt }
    }

    func todayCaffeineMg(on date: Date = Date(), calendar: Calendar = .current) -> Int {
        todayCaffeineLogs(on: date, calendar: calendar).reduce(0) { $0 + $1.milligrams }
    }

    func estimatedBedtimeCaffeineMg(
        bedtimeHour: Int = 23,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        let clampedHour = min(max(bedtimeHour, 0), 23)
        let bedtime = calendar.date(bySettingHour: clampedHour, minute: 0, second: 0, of: referenceDate)
            ?? referenceDate
        let halfLife = snapshot.effectiveCaffeinePolicy.halfLifeHours
        let total = snapshot.allCaffeineLogs.reduce(0.0) {
            $0 + $1.remainingMilligrams(at: bedtime, halfLifeHours: halfLife)
        }
        return Int(total.rounded())
    }

    @discardableResult
    func saveSupplementStackItem(_ schedule: SupplementSchedule) async -> Bool {
        do {
            try await repository.saveSupplementStackItem(schedule)
            await refresh()
            status = "Saved \(schedule.name) to stack."
            return true
        } catch {
            status = "Could not save supplement."
            return false
        }
    }

    @discardableResult
    func deleteSupplementStackItem(id: UUID) async -> Bool {
        do {
            try await repository.deleteSupplementStackItem(id: id)
            await refresh()
            status = "Removed supplement from stack."
            return true
        } catch {
            status = "Could not remove supplement."
            return false
        }
    }

    @discardableResult
    func logSupplementItem(id: UUID, at date: Date = Date()) async -> SupplementIntakeLog? {
        do {
            let log = try await repository.logScheduledSupplement(id: id, at: date)
            await refresh()
            status = "Logged \(log.scheduleName)."
            return log
        } catch {
            status = "Could not log supplement."
            return nil
        }
    }

    @discardableResult
    func logAllDueSupplements(
        at date: Date = Date(),
        calendar: Calendar = .current
    ) async -> [SupplementIntakeLog]? {
        do {
            let created = try await repository.logAllDueSupplements(on: date, calendar: calendar)
            await refresh()
            status = created.isEmpty
                ? "All stack supplements already taken today."
                : "Logged \(created.count) due supplement\(created.count == 1 ? "" : "s")."
            return created
        } catch {
            status = "Could not log supplements."
            return nil
        }
    }

    @discardableResult
    func logCaffeine(
        milligrams: Int,
        source: CaffeineSource,
        customSourceLabel: String? = nil,
        loggedAt: Date = Date(),
        notes: String? = nil,
        servingMillilitres: Int? = nil
    ) async -> CaffeineIntakeLog? {
        do {
            let log = try CaffeineIntakeLog(
                milligrams: milligrams,
                source: source,
                customSourceLabel: customSourceLabel,
                loggedAt: loggedAt,
                notes: notes,
                servingMillilitres: servingMillilitres
            )
            try await repository.restoreCaffeineLog(log)
            await refresh()
            status = "Logged \(log.milligrams) mg \(log.displaySourceName)."
            return log
        } catch {
            status = "Enter a caffeine amount greater than zero."
            return nil
        }
    }

    @discardableResult
    func deleteCaffeineLog(id: UUID) async -> Bool {
        do {
            try await repository.deleteCaffeineLog(id: id)
            await refresh()
            status = "Removed caffeine entry."
            return true
        } catch {
            status = "Could not remove caffeine entry."
            return false
        }
    }

    @discardableResult
    func saveCaffeinePolicy(_ policy: CaffeinePolicy) async -> Bool {
        do {
            try await repository.saveCaffeinePolicy(policy)
            await refresh()
            status = "Saved caffeine limit (\(policy.dailyLimitMg) mg)."
            return true
        } catch {
            status = "Could not save caffeine limit."
            return false
        }
    }
}
