import BioCoachDomain
import Foundation

extension DailyRoutineEvaluator {
    static func evaluateSupplements(
        _ item: RoutineItem,
        slots: Set<SupplementTimingSlot>,
        input: HistoricalAnalytics3DEngine.Input
    ) -> EvaluatedRoutineItem {
        let cal = input.calendar
        let scheduled = input.wellnessSnapshot.allSupplements.filter { slots.contains($0.timingSlot) }
        let takenIDs = Set(
            input.wellnessSnapshot.supplementLogs
                .filter { cal.isDate($0.loggedAt, inSameDayAs: input.referenceDate) }
                .map(\.scheduleID)
        )
        guard !scheduled.isEmpty else {
            return EvaluatedRoutineItem(item: item, status: .due, detailText: "Add or log stack")
        }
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
        let todayLogs = input.wellnessSnapshot.allCaffeineLogs.filter {
            cal.isDate($0.loggedAt, inSameDayAs: input.referenceDate)
        }
        let totalMg = todayLogs.reduce(0) { $0 + $1.milligrams }
        guard totalMg > 0 else {
            return EvaluatedRoutineItem(item: item, status: .due, detailText: "Log coffee or skip")
        }
        let cap = input.wellnessSnapshot.effectiveCaffeinePolicy.dailyLimitMg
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
            input.wellnessSnapshot.waterRoutine?.dailyGoalMillilitres
                ?? WaterRoutine.defaultDailyGoalMillilitres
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
                detailText: "Start session or \(mvsMinutes)m MVS"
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
