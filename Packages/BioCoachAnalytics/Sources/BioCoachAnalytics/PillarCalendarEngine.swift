public import BioCoachDomain
public import Foundation

/// Deterministic calculator for daily 5-pillar goal completion across any month or date range.
public enum PillarCalendarEngine {
    public static func month(
        containing monthDate: Date,
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds = .standard
    ) -> PillarCalendarMonth {
        let cal = input.calendar
        let comps = cal.dateComponents([.year, .month], from: monthDate)
        let firstNoon = noonDate(year: comps.year ?? 2000, month: comps.month ?? 1, day: 1, calendar: cal)
        let monthStart = cal.startOfDay(for: firstNoon)
        let dayCount = cal.range(of: .day, in: .month, for: firstNoon)?.count ?? 30
        let lastNoon = noonDate(
            year: comps.year ?? 2000,
            month: comps.month ?? 1,
            day: dayCount,
            calendar: cal
        )
        let days = range(from: monthStart, to: lastNoon, input: input, thresholds: thresholds)
        let counts = Dictionary(uniqueKeysWithValues: PillarKind.allCases.map { pillar in
            (pillar, days.count { $0.detail(for: pillar)?.status == .met })
        })
        let sweepDays = days.count { day in
            !day.isFuture && day.metCount > 0 && day.pillars.allSatisfy(\.status.isMetOrProtected)
        }
        return PillarCalendarMonth(
            monthStart: monthStart,
            days: days,
            pillarMetCounts: counts,
            fullSweepDays: sweepDays
        )
    }

    public static func range(
        from startDate: Date,
        to endDate: Date,
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds = .standard
    ) -> [PillarCalendarDay] {
        let cal = input.calendar
        let firstNoon = noonAnchor(for: startDate, calendar: cal)
        let lastNoon = noonAnchor(for: endDate, calendar: cal)
        guard firstNoon <= lastNoon else { return [] }

        let index = PillarCalendarDataIndex(input: input)
        let todayID = DailyHealthSnapshot.dayIdentifier(for: input.referenceDate, calendar: cal)
        let priorNoon = cal.date(byAdding: .day, value: -1, to: firstNoon)
        var priorStatuses = priorNoon.map { noon in
            rawStatuses(
                for: cal.startOfDay(for: noon),
                todayID: todayID,
                index: index,
                thresholds: thresholds
            )
        } ?? [:]

        return calendarDays(from: firstNoon, to: lastNoon, calendar: cal).map { day in
            let built = buildDay(
                day,
                todayID: todayID,
                index: index,
                thresholds: thresholds,
                priorStatuses: priorStatuses
            )
            priorStatuses = Dictionary(
                uniqueKeysWithValues: built.pillars.map { ($0.pillar, $0.status) }
            )
            return built
        }
    }

    private static func buildDay(
        _ day: Date,
        todayID: String,
        index: PillarCalendarDataIndex,
        thresholds: PillarGoalThresholds,
        priorStatuses: [PillarKind: PillarGoalStatus]
    ) -> PillarCalendarDay {
        let dayID = DailyHealthSnapshot.dayIdentifier(for: day, calendar: index.calendar)
        let isToday = dayID == todayID
        guard dayID <= todayID else {
            return futureDay(day, dayID: dayID, thresholds: thresholds)
        }
        let habits = habitMap(for: dayID, index: index, thresholds: thresholds)
        let context = PillarProtectionContext(
            day: day,
            isToday: isToday,
            isPaused: index.isPaused(on: day),
            index: index,
            thresholds: thresholds
        )
        let rawDetails = [
            evaluatePhysique(dayID: dayID, index: index, thresholds: thresholds),
            evaluateLongevity(dayID: dayID, index: index, thresholds: thresholds),
            evaluateStrength(day: day, dayID: dayID, index: index, thresholds: thresholds),
            evaluateConsistency(habits: habits),
            evaluateReadiness(dayID: dayID, index: index),
        ]
        let finalDetails = rawDetails.map { detail in
            applyProtection(detail: detail, priorStatus: priorStatuses[detail.pillar], context: context)
        }
        return PillarCalendarDay(
            id: dayID,
            date: day,
            isToday: isToday,
            isFuture: false,
            pillars: finalDetails,
            habitHits: habits
        )
    }
}
