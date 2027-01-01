import Foundation
import SpindleDomain

extension DailyRoutineEvaluator {
    /// Every time the logs show a step as done. Empty for a step that is only ever ticked by hand.
    static func doneDates(
        for kind: RoutineItemKind,
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds
    ) -> [Date] {
        switch kind {
        case .weighIn:
            input.measurements.checkIns
                .filter { $0.readings.contains { $0.kind == .weight } }
                .map(\.scheduledAt)
        case .bodyMeasurements:
            input.measurements.checkIns.filter(\.hasTapeOrPhoto).map(\.scheduledAt)
        case .moodEnergyCheckIn:
            input.healthSnapshots
                .filter { $0.mood != nil }
                .compactMap { dayDate(for: $0.id, calendar: input.calendar) }
        case .morningSupplements: stackDates(slots: [.morning, .withMeal], input: input)
        case .eveningSupplements: stackDates(slots: [.evening], input: input)
        case .caffeineLog:
            input.wellnessSnapshot.caffeineLogs.filter { $0.milligrams > 0 }.map(\.loggedAt)
        case .hydrationTarget: hydratedDates(input: input, thresholds: thresholds)
        case .workoutOrMVS:
            input.workouts.filter { $0.sets.contains { !$0.isWarmup } }.map(\.startedAt)
        case .eveningCloseout: []
        }
    }

    /// Days on which every supplement of these slots was taken.
    private static func stackDates(
        slots: Set<SupplementTimingSlot>, input: HistoricalAnalytics3DEngine.Input
    ) -> [Date] {
        let scheduled = Set(
            input.wellnessSnapshot.supplements.filter { slots.contains($0.timingSlot) }.map(\.id)
        )
        guard !scheduled.isEmpty else { return [] }
        let logsByDay = Dictionary(grouping: input.wellnessSnapshot.supplementLogs) {
            DailyHealthSnapshot.dayIdentifier(for: $0.loggedAt, calendar: input.calendar)
        }
        return logsByDay.compactMap { dayID, logs in
            scheduled.isSubset(of: logs.map(\.scheduleID))
                ? dayDate(for: dayID, calendar: input.calendar) : nil
        }
    }

    private static func hydratedDates(
        input: HistoricalAnalytics3DEngine.Input, thresholds: PillarGoalThresholds
    ) -> [Date] {
        let goal = max(1, input.wellnessSnapshot.waterRoutine.dailyGoalMillilitres)
        let totals = input.wellnessSnapshot.waterLogs.reduce(into: [String: Int]()) { totals, log in
            let dayID = DailyHealthSnapshot.dayIdentifier(for: log.loggedAt, calendar: input.calendar)
            totals[dayID, default: 0] += log.effectiveHydrationMillilitres
        }
        return totals.compactMap { dayID, total in
            Double(total) / Double(goal) >= thresholds.hydrationTargetRatio
                ? dayDate(for: dayID, calendar: input.calendar) : nil
        }
    }
}

extension MeasurementCheckIn {
    var hasTapeOrPhoto: Bool {
        !progressPhotoIDs.isEmpty || readings.contains { $0.kind != .weight && $0.kind != .height }
    }
}
