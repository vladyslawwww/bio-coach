import Foundation
import SpindleDomain

extension DailyRoutineEvaluator {
    /// A stack is only a step once there is something in it.
    static func hasUse(_ kind: RoutineItemKind, _ input: HistoricalAnalytics3DEngine.Input) -> Bool {
        let supplements = input.wellnessSnapshot.supplements
        return switch kind {
        case .morningSupplements: supplements
            .contains { $0.timingSlot == .morning || $0.timingSlot == .withMeal }
        case .eveningSupplements: supplements.contains { $0.timingSlot == .evening }
        default: true
        }
    }

    static func evaluateSupplements(
        _ item: RoutineItem,
        slots: Set<SupplementTimingSlot>,
        input: HistoricalAnalytics3DEngine.Input
    ) -> EvaluatedRoutineItem {
        let cal = input.calendar
        let scheduled = input.wellnessSnapshot.supplements.filter { slots.contains($0.timingSlot) }
        let takenIDs = Set(
            input.wellnessSnapshot.supplementLogs
                .filter { cal.isDate($0.loggedAt, inSameDayAs: input.referenceDate) }
                .map(\.scheduleID)
        )
        let takenCount = scheduled.count { takenIDs.contains($0.id) }
        let status: RoutineItemStatus = takenCount >= scheduled.count ? .completedAuto : .due
        return EvaluatedRoutineItem(
            item: item,
            status: status,
            detailText: "\(takenCount)/\(scheduled.count) taken"
        )
    }

    static func evaluateCaffeine(
        _ item: RoutineItem,
        input: HistoricalAnalytics3DEngine.Input
    ) -> EvaluatedRoutineItem {
        let cal = input.calendar
        let todayLogs = input.wellnessSnapshot.caffeineLogs.filter {
            cal.isDate($0.loggedAt, inSameDayAs: input.referenceDate)
        }
        let totalMg = todayLogs.reduce(0) { $0 + $1.milligrams }
        guard totalMg > 0 else {
            return EvaluatedRoutineItem(item: item, status: .due, detailText: "Log coffee or skip")
        }
        let cap = input.wellnessSnapshot.caffeinePolicy.dailyLimitMg
        return EvaluatedRoutineItem(
            item: item,
            status: .completedAuto,
            detailText: "\(totalMg) / \(cap) mg logged"
        )
    }

    static func evaluateHydration(
        _ item: RoutineItem,
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds
    ) -> EvaluatedRoutineItem {
        let cal = input.calendar
        let totalMl = input.wellnessSnapshot.waterLogs
            .filter { cal.isDate($0.loggedAt, inSameDayAs: input.referenceDate) }
            .reduce(0) { $0 + $1.effectiveHydrationMillilitres }
        let goalMl = max(
            1,
            input.wellnessSnapshot.waterRoutine.dailyGoalMillilitres
        )
        let ratio = Double(totalMl) / Double(goalMl)
        let status: RoutineItemStatus = ratio >= thresholds.hydrationTargetRatio ? .completedAuto : .due
        return EvaluatedRoutineItem(item: item, status: status, detailText: "\(totalMl) / \(goalMl) mL")
    }

    static func evaluateWorkout(
        _ item: RoutineItem,
        input: HistoricalAnalytics3DEngine.Input,
        mvsMinutes: Int
    ) -> EvaluatedRoutineItem {
        let cal = input.calendar
        let workingSets = input.workouts
            .filter {
                $0.startedAt <= input.referenceDate
                    && cal.isDate($0.startedAt, inSameDayAs: input.referenceDate)
            }
            .flatMap(\.sets)
            .count { !$0.isWarmup }
        guard workingSets > 0 else {
            return EvaluatedRoutineItem(
                item: item,
                status: .due,
                detailText: "Full session, or \(mvsMinutes) min"
            )
        }
        let suffix = workingSets == 1 ? "set" : "sets"
        return EvaluatedRoutineItem(
            item: item,
            status: .completedAuto,
            detailText: "\(workingSets) working \(suffix)"
        )
    }
}
