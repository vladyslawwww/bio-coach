import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    struct NutritionDayAccumulator {
        var dates: [String: Date] = [:]
        var hydration: [String: Int] = [:]
        var supps: [String: Set<UUID>] = [:]
        var caffeine: [String: Int] = [:]
        var nutrition: [String: DailyNutrition] = [:]

        mutating func recordDay(_ date: Date, calendar: Calendar) -> String {
            let id = DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
            dates[id] = calendar.startOfDay(for: date)
            return id
        }
    }

    static func accumulateNutritionDays(cutoff: Date?, input: Input) -> NutritionDayAccumulator {
        var acc = NutritionDayAccumulator()
        let cal = input.calendar
        input.healthSnapshots
            .filter { isInWindow($0.day, cutoff: cutoff, input: input) }
            .forEach { snap in
                acc.dates[snap.id] = cal.startOfDay(for: snap.day)
                acc.nutrition[snap.id] = snap.nutrition ?? acc.nutrition[snap.id]
            }
        input.wellnessSnapshot.waterLogs
            .filter { isInWindow($0.loggedAt, cutoff: cutoff, input: input) }
            .forEach { log in
                let id = acc.recordDay(log.loggedAt, calendar: cal)
                acc.hydration[id, default: 0] += log.effectiveHydrationMillilitres
            }
        input.wellnessSnapshot.supplementLogs
            .filter { isInWindow($0.loggedAt, cutoff: cutoff, input: input) }
            .forEach { log in
                let id = acc.recordDay(log.loggedAt, calendar: cal)
                acc.supps[id, default: []].insert(log.scheduleID)
            }
        input.wellnessSnapshot.allCaffeineLogs
            .filter { isInWindow($0.loggedAt, cutoff: cutoff, input: input) }
            .forEach { log in
                let id = acc.recordDay(log.loggedAt, calendar: cal)
                acc.caffeine[id, default: 0] += log.milligrams
            }
        return acc
    }
}
