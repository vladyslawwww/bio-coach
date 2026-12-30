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
        let monthStart = cal.date(from: comps) ?? cal.startOfDay(for: monthDate)
        let dayCount = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let monthEnd = cal.date(byAdding: .day, value: max(0, dayCount - 1), to: monthStart) ?? monthStart
        let days = range(from: monthStart, to: monthEnd, input: input, thresholds: thresholds)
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
        let first = cal.startOfDay(for: startDate)
        let last = cal.startOfDay(for: endDate)
        guard first <= last else { return [] }

        let index = PillarCalendarDataIndex(input: input)
        let todayStart = cal.startOfDay(for: input.referenceDate)
        let priorDay = cal.date(byAdding: .day, value: -1, to: first)
        var priorStatuses = priorDay.map { day in
            rawStatuses(for: day, todayStart: todayStart, index: index, thresholds: thresholds)
        } ?? [:]

        return calendarDays(from: first, to: last, calendar: cal).map { day in
            let built = buildDay(
                day,
                todayStart: todayStart,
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

    private static func calendarDays(from first: Date, to last: Date, calendar: Calendar) -> [Date] {
        sequence(first: first) { current in
            guard
                let next = calendar.date(byAdding: .day, value: 1, to: current),
                next > current,
                next <= last
            else { return nil }
            return next
        }.map(\.self)
    }

    private static func buildDay(
        _ day: Date,
        todayStart: Date,
        index: PillarCalendarDataIndex,
        thresholds: PillarGoalThresholds,
        priorStatuses: [PillarKind: PillarGoalStatus]
    ) -> PillarCalendarDay {
        let dayID = DailyHealthSnapshot.dayIdentifier(for: day, calendar: index.calendar)
        let isToday = day == todayStart
        guard day <= todayStart else {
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
            applyProtection(
                detail: detail,
                priorStatus: priorStatuses[detail.pillar],
                context: context
            )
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

    private static func futureDay(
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

    private static func rawStatuses(
        for day: Date,
        todayStart: Date,
        index: PillarCalendarDataIndex,
        thresholds: PillarGoalThresholds
    ) -> [PillarKind: PillarGoalStatus] {
        guard day <= todayStart else { return [:] }
        let dayID = DailyHealthSnapshot.dayIdentifier(for: day, calendar: index.calendar)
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
