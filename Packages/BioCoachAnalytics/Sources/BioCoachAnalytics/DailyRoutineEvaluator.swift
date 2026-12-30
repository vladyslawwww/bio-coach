public import BioCoachDomain
import Foundation

/// Pure deterministic evaluator linking `DailyRoutineArchive` with logged health/training/wellness data.
public enum DailyRoutineEvaluator {
    private struct EvaluationContext {
        let dayID: String
        let input: HistoricalAnalytics3DEngine.Input
        let thresholds: PillarGoalThresholds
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
        let detected = detectAutoStatus(
            item,
            dayID: context.dayID,
            input: context.input,
            thresholds: context.thresholds
        )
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
        return detected
    }

    private static func detectAutoStatus(
        _ item: RoutineItem,
        dayID: String,
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds
    ) -> EvaluatedRoutineItem {
        switch item.kind {
        case .weighIn: evaluateWeighIn(item, dayID: dayID, input: input)
        case .bodyMeasurements: evaluateMeasurements(item, dayID: dayID, input: input)
        case .moodEnergyCheckIn: evaluateMood(item, dayID: dayID, input: input)
        case .morningSupplements: evaluateSupplements(item, slots: [.morning, .withMeal], input: input)
        case .caffeineLog: evaluateCaffeine(item, input: input)
        case .hydrationTarget: evaluateHydration(item, input: input, thresholds: thresholds)
        case .workoutOrMVS: evaluateWorkout(item, input: input)
        case .eveningSupplements: evaluateSupplements(item, slots: [.evening], input: input)
        case .eveningCloseout:
            EvaluatedRoutineItem(item: item, status: .due, detailText: "Review pillars & wrap up")
        }
    }

    static func cadenceNotDueStatus(
        item: RoutineItem,
        lastLoggedAt: Date?,
        referenceDate: Date,
        calendar: Calendar
    ) -> EvaluatedRoutineItem? {
        guard item.cadenceDays > 1, let lastLoggedAt else { return nil }
        let lastDay = calendar.startOfDay(for: lastLoggedAt)
        let today = calendar.startOfDay(for: referenceDate)
        let elapsed = calendar.dateComponents([.day], from: lastDay, to: today).day ?? 0
        guard elapsed >= 0, elapsed < item.cadenceDays else { return nil }
        let remaining = item.cadenceDays - elapsed
        return EvaluatedRoutineItem(
            item: item,
            status: .notDueYet(daysUntilDue: remaining),
            detailText: "Next in \(remaining)d"
        )
    }
}
