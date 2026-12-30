import BioCoachDomain
import Foundation

extension DailyRoutineEvaluator {
    static func latestSupplementCompletionDate(
        slots: Set<SupplementTimingSlot>,
        before todayID: String,
        input: HistoricalAnalytics3DEngine.Input
    ) -> Date? {
        let scheduledIDs = Set(
            input.wellnessSnapshot.allSupplements
                .filter { slots.contains($0.timingSlot) }
                .map(\.id)
        )
        guard !scheduledIDs.isEmpty else { return nil }
        let cal = input.calendar
        let logsByDay = Dictionary(grouping: input.wellnessSnapshot.supplementLogs) {
            DailyHealthSnapshot.dayIdentifier(for: $0.loggedAt, calendar: cal)
        }
        let latestDayID = logsByDay.compactMap { dayID, logs -> String? in
            guard dayID < todayID else { return nil }
            let taken = Set(logs.map(\.scheduleID))
            return scheduledIDs.isSubset(of: taken) ? dayID : nil
        }.max()
        return latestDayID.flatMap { dayDate(for: $0, calendar: cal) }
    }

    static func latestCaffeineDate(
        before todayID: String,
        input: HistoricalAnalytics3DEngine.Input
    ) -> Date? {
        let cal = input.calendar
        return input.wellnessSnapshot.allCaffeineLogs.compactMap { log -> Date? in
            guard log.milligrams > 0 else { return nil }
            let dayID = DailyHealthSnapshot.dayIdentifier(for: log.loggedAt, calendar: cal)
            return dayID < todayID ? log.loggedAt : nil
        }.max()
    }

    static func latestHydrationDate(
        before todayID: String,
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds
    ) -> Date? {
        let cal = input.calendar
        let goalMl = max(
            1,
            input.wellnessSnapshot.waterRoutine?.dailyGoalMillilitres
                ?? WaterRoutine.defaultDailyGoalMillilitres
        )
        let totalsByDay = input.wellnessSnapshot.waterLogs.reduce(into: [String: Int]()) { acc, log in
            let dayID = DailyHealthSnapshot.dayIdentifier(for: log.loggedAt, calendar: cal)
            if dayID < todayID {
                acc[dayID, default: 0] += log.effectiveHydrationMillilitres
            }
        }
        let latestDayID = totalsByDay.compactMap { dayID, ml -> String? in
            Double(ml) / Double(goalMl) >= thresholds.hydrationTargetRatio ? dayID : nil
        }.max()
        return latestDayID.flatMap { dayDate(for: $0, calendar: cal) }
    }

    static func latestWorkoutDate(
        before todayID: String,
        input: HistoricalAnalytics3DEngine.Input
    ) -> Date? {
        let cal = input.calendar
        return input.workouts.compactMap { workout -> Date? in
            guard workout.sets.contains(where: { !$0.isWarmup }) else { return nil }
            let dayID = DailyHealthSnapshot.dayIdentifier(for: workout.startedAt, calendar: cal)
            return dayID < todayID ? workout.startedAt : nil
        }.max()
    }
}
