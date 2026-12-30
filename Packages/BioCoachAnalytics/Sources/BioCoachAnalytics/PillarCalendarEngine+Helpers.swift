import BioCoachDomain
import Foundation

extension PillarCalendarEngine {
    /// Steps calendar days using noon anchors so midnight DST transitions (e.g. America/Sao_Paulo)
    /// never skip or duplicate a day.
    static func calendarDays(from firstNoon: Date, to lastNoon: Date, calendar: Calendar) -> [Date] {
        sequence(first: firstNoon) { current in
            guard
                let next = calendar.date(byAdding: .day, value: 1, to: current),
                next > current,
                next <= lastNoon
            else { return nil }
            return noonAnchor(for: next, calendar: calendar)
        }.map { calendar.startOfDay(for: $0) }
    }

    static func noonAnchor(for date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return noonDate(
            year: comps.year ?? 2000,
            month: comps.month ?? 1,
            day: comps.day ?? 1,
            calendar: calendar
        )
    }

    static func noonDate(year: Int, month: Int, day: Int, calendar: Calendar) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return calendar.date(from: comps) ?? Date(timeIntervalSince1970: 0)
    }

    static func futureDay(
        _ day: Date,
        dayID: String,
        thresholds: PillarGoalThresholds
    ) -> PillarCalendarDay {
        let openDetails = PillarKind.allCases.map { pillar in
            PillarDayDetail(
                pillar: pillar,
                status: .open,
                goalSummary: goalLabel(for: pillar, thresholds: thresholds),
                actualSummary: "Upcoming",
                progress: 0
            )
        }
        return PillarCalendarDay(
            id: dayID,
            date: day,
            isToday: false,
            isFuture: true,
            pillars: openDetails,
            habitHits: [:]
        )
    }

    static func rawStatuses(
        for day: Date,
        todayID: String,
        index: PillarCalendarDataIndex,
        thresholds: PillarGoalThresholds
    ) -> [PillarKind: PillarGoalStatus] {
        let dayID = DailyHealthSnapshot.dayIdentifier(for: day, calendar: index.calendar)
        guard dayID <= todayID else { return [:] }
        let habits = habitMap(for: dayID, index: index, thresholds: thresholds)
        return [
            .physique: evaluatePhysique(dayID: dayID, index: index, thresholds: thresholds).status,
            .longevity: evaluateLongevity(dayID: dayID, index: index, thresholds: thresholds).status,
            .strength: evaluateStrength(day: day, dayID: dayID, index: index, thresholds: thresholds).status,
            .consistency: evaluateConsistency(habits: habits).status,
            .readiness: evaluateReadiness(dayID: dayID, index: index).status,
        ]
    }
}
