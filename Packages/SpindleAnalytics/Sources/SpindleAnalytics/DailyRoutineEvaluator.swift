import Foundation
public import SpindleDomain

/// Pure deterministic evaluator linking `DailyRoutineArchive` with logged health/training/wellness data.
public enum DailyRoutineEvaluator {
    struct EvaluationContext {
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
        let evaluated = list(archive.config, wellness: input.wellnessSnapshot).map { item in
            evaluateItem(item, context: context)
        }
        return DailyRoutineEvaluation(dayID: dayID, activeSlot: activeSlot, items: evaluated)
    }

    /// The steps the day asks for. A stack is only one of them once there is something in it.
    public static func list(
        _ config: DailyRoutineConfig, wellness: WellnessRoutineSnapshot
    ) -> [RoutineItem] {
        let slots = Set(wellness.supplements.map(\.timingSlot))
        return config.items.filter { item in
            guard item.isEnabled else { return false }
            return switch item.kind {
            case .morningSupplements: !slots.isDisjoint(with: [.morning, .withMeal])
            case .eveningSupplements: slots.contains(.evening)
            default: true
            }
        }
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
                detailText: "Skipped today"
            )
        }
        return waiting(item, context: context) ?? detected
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
}
