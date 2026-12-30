import BioCoachDomain
import Foundation

extension DailyRoutineEvaluator {
    static func latestAutoCompletionDate(
        for item: RoutineItem,
        before todayID: String,
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds
    ) -> Date? {
        switch item.kind {
        case .weighIn: latestWeighInDate(before: todayID, input: input)
        case .bodyMeasurements: latestMeasurementDate(before: todayID, input: input)
        case .moodEnergyCheckIn: latestMoodDate(before: todayID, input: input)
        case .morningSupplements:
            latestSupplementCompletionDate(slots: [.morning, .withMeal], before: todayID, input: input)
        case .eveningSupplements:
            latestSupplementCompletionDate(slots: [.evening], before: todayID, input: input)
        case .caffeineLog: latestCaffeineDate(before: todayID, input: input)
        case .hydrationTarget:
            latestHydrationDate(before: todayID, input: input, thresholds: thresholds)
        case .workoutOrMVS: latestWorkoutDate(before: todayID, input: input)
        case .eveningCloseout: nil
        }
    }

    private static func latestWeighInDate(
        before todayID: String,
        input: HistoricalAnalytics3DEngine.Input
    ) -> Date? {
        let cal = input.calendar
        return input.measurements.checkIns.compactMap { checkIn -> Date? in
            guard checkIn.readings.contains(where: { $0.kind == .weight }) else { return nil }
            let dayID = DailyHealthSnapshot.dayIdentifier(for: checkIn.scheduledAt, calendar: cal)
            return dayID < todayID ? checkIn.scheduledAt : nil
        }.max()
    }

    private static func latestMeasurementDate(
        before todayID: String,
        input: HistoricalAnalytics3DEngine.Input
    ) -> Date? {
        let cal = input.calendar
        return input.measurements.checkIns.compactMap { checkIn -> Date? in
            let hasTape = !checkIn.progressPhotoIDs.isEmpty
                || checkIn.readings.contains { $0.kind != .weight && $0.kind != .height }
            guard hasTape else { return nil }
            let dayID = DailyHealthSnapshot.dayIdentifier(for: checkIn.scheduledAt, calendar: cal)
            return dayID < todayID ? checkIn.scheduledAt : nil
        }.max()
    }

    private static func latestMoodDate(
        before todayID: String,
        input: HistoricalAnalytics3DEngine.Input
    ) -> Date? {
        let latestDayID = input.healthSnapshots
            .filter { $0.mood != nil && $0.id < todayID }
            .map(\.id)
            .max()
        return latestDayID.flatMap { dayDate(for: $0, calendar: input.calendar) }
    }
}
