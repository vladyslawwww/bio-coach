import Foundation
import SpindleDomain

extension WellnessRoutineStore {
    func caffeineLogs(on date: Date = Date(), calendar: Calendar = .current) -> [CaffeineIntakeLog] {
        snapshot.caffeineLogs.filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }.reversed()
    }

    func caffeineMg(on date: Date = Date(), calendar: Calendar = .current) -> Int {
        caffeineLogs(on: date, calendar: calendar).reduce(0) { $0 + $1.milligrams }
    }

    func estimatedBedtimeCaffeineMg(
        bedtimeHour: Int = 23,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        let clampedHour = min(max(bedtimeHour, 0), 23)
        let bedtime = calendar.date(bySettingHour: clampedHour, minute: 0, second: 0, of: referenceDate)
            ?? referenceDate
        let halfLife = snapshot.caffeinePolicy.halfLifeHours
        let total = snapshot.caffeineLogs.reduce(0.0) {
            $0 + $1.remainingMilligrams(at: bedtime, halfLifeHours: halfLife)
        }
        return Int(total.rounded())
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
            return await saveCaffeine(log) ? log : nil
        } catch { return nil }
    }

    @discardableResult
    func saveCaffeine(_ log: CaffeineIntakeLog) async -> Bool {
        await change(
            failure: "Could not save the caffeine entry.",
            success: { _ in "Logged \(log.milligrams) mg \(log.displaySourceName)." },
            { $0.saveCaffeine(log) }
        ) != nil
    }

    @discardableResult
    func deleteCaffeineLog(id: UUID) async -> Bool {
        await change(
            failure: "Could not remove caffeine entry.",
            success: { _ in "Removed caffeine entry." },
            { $0.removeCaffeine(id: id) }
        ) != nil
    }

    @discardableResult
    func saveCaffeinePolicy(_ policy: CaffeinePolicy) async -> Bool {
        await change(
            failure: "Could not save caffeine limit.",
            success: { _ in "Saved caffeine limit (\(policy.dailyLimitMg) mg)." },
            { $0.caffeinePolicy = policy }
        ) != nil
    }
}
