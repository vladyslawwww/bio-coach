public import BioCoachDomain
import Foundation

/// Pure deterministic evaluator linking `DailyRoutineArchive` with logged health/training/wellness data.
public enum DailyRoutineEvaluator {
    private struct EvaluationContext {
        let dayID: String
        let input: HistoricalAnalytics3DEngine.Input
        let thresholds: PillarGoalThresholds
        let preferredMVSMinutes: Int
        let dayOverrides: [String: RoutineDayOverride]
        let completedManual: Set<String>
        let skipped: Set<String>
    }

    public static func evaluate(
        archive: DailyRoutineArchive,
        input: HistoricalAnalytics3DEngine.Input
    ) -> DailyRoutineEvaluation {
        let cal = input.calendar
        let dayID = DailyHealthSnapshot.dayIdentifier(for: input.referenceDate, calendar: cal)
        let activeSlot = archive.config.activeSlot(at: input.referenceDate, calendar: cal)
        let override = archive.override(for: dayID)
        let context = EvaluationContext(
            dayID: dayID,
            input: input,
            thresholds: archive.config.pillarThresholds,
            preferredMVSMinutes: archive.config.preferredMVSMinutes,
            dayOverrides: archive.dayOverrides,
            completedManual: Set(override.completedItemIDs),
            skipped: Set(override.skippedItemIDs)
        )
        let evaluated = archive.config.items.filter(\.isEnabled).map { item in
            evaluateItem(item, context: context)
        }
        return DailyRoutineEvaluation(dayID: dayID, activeSlot: activeSlot, items: evaluated)
    }

    private static func evaluateItem(
        _ item: RoutineItem,
        context: EvaluationContext
    ) -> EvaluatedRoutineItem {
        let detected = detectAutoStatus(item, context: context)
        if detected.status == .completedAuto {
            return detected
        }
        if context.completedManual.contains(item.id) {
            return EvaluatedRoutineItem(item: item, status: .completedManual, detailText: "Checked off")
        }
        if context.skipped.contains(item.id) {
            return EvaluatedRoutineItem(
                item: item,
                status: .skipped,
                detailText: "Skipped today · zero shame"
            )
        }
        let cadenceDays = item.kind == .bodyMeasurements
            ? context.input.measurements.schedule?.cadenceDays ?? item.cadenceDays
            : item.cadenceDays
        if cadenceDays > 1 {
            let latestAuto = latestAutoCompletionDate(
                for: item,
                before: context.dayID,
                input: context.input,
                thresholds: context.thresholds
            )
            let latestManual = latestManualCompletionDate(
                itemID: item.id,
                before: context.dayID,
                overrides: context.dayOverrides,
                calendar: context.input.calendar
            )
            let lastLoggedAt = [latestAuto, latestManual].compactMap(\.self).max()
            if let cadence = cadenceNotDueStatus(
                item: item,
                cadenceDays: cadenceDays,
                lastLoggedAt: lastLoggedAt,
                referenceDate: context.input.referenceDate,
                calendar: context.input.calendar
            ) {
                return cadence
            }
        }
        return detected
    }

    private static func detectAutoStatus(
        _ item: RoutineItem,
        context: EvaluationContext
    ) -> EvaluatedRoutineItem {
        let dayID = context.dayID
        let input = context.input
        let thresholds = context.thresholds
        return switch item.kind {
        case .weighIn: evaluateWeighIn(item, dayID: dayID, input: input)
        case .bodyMeasurements: evaluateMeasurements(item, dayID: dayID, input: input)
        case .moodEnergyCheckIn: evaluateMood(item, dayID: dayID, input: input)
        case .morningSupplements: evaluateSupplements(item, slots: [.morning, .withMeal], input: input)
        case .caffeineLog: evaluateCaffeine(item, input: input)
        case .hydrationTarget: evaluateHydration(item, input: input, thresholds: thresholds)
        case .workoutOrMVS: evaluateWorkout(item, input: input, mvsMinutes: context.preferredMVSMinutes)
        case .eveningSupplements: evaluateSupplements(item, slots: [.evening], input: input)
        case .eveningCloseout:
            EvaluatedRoutineItem(item: item, status: .due, detailText: "Review pillars & wrap up")
        }
    }

    /// Computes calendar day differences using noon anchors so midnight DST transitions
    /// (e.g. America/Sao_Paulo) never undercount elapsed days.
    static func cadenceNotDueStatus(
        item: RoutineItem,
        cadenceDays: Int,
        lastLoggedAt: Date?,
        referenceDate: Date,
        calendar: Calendar
    ) -> EvaluatedRoutineItem? {
        guard let lastLoggedAt else { return nil }
        let elapsed = calendarDaysBetween(lastLoggedAt, and: referenceDate, calendar: calendar)
        guard elapsed >= 0, elapsed < cadenceDays else { return nil }
        let remaining = cadenceDays - elapsed
        return EvaluatedRoutineItem(
            item: item,
            status: .notDueYet(daysUntilDue: remaining),
            detailText: "Next in \(remaining)d"
        )
    }

    private static func calendarDaysBetween(_ from: Date, and to: Date, calendar: Calendar) -> Int {
        let fromNoon = noonAnchor(for: from, calendar: calendar)
        let toNoon = noonAnchor(for: to, calendar: calendar)
        return calendar.dateComponents([.day], from: fromNoon, to: toNoon).day ?? 0
    }

    private static func noonAnchor(for date: Date, calendar: Calendar) -> Date {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        var comps = DateComponents()
        comps.year = parts.year
        comps.month = parts.month
        comps.day = parts.day
        comps.hour = 12
        return calendar.date(from: comps) ?? date
    }

    static func dayDate(for dayID: String, calendar: Calendar) -> Date? {
        let parts = dayID.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        comps.hour = 12
        return calendar.date(from: comps)
    }

    private static func latestManualCompletionDate(
        itemID: String,
        before todayID: String,
        overrides: [String: RoutineDayOverride],
        calendar: Calendar
    ) -> Date? {
        let latestDayID = overrides.values
            .filter { $0.dayID < todayID && $0.completedItemIDs.contains(itemID) }
            .map(\.dayID)
            .max()
        return latestDayID.flatMap { dayDate(for: $0, calendar: calendar) }
    }
}
