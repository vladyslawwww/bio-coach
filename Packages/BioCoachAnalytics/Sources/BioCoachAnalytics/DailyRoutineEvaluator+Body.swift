import BioCoachDomain
import Foundation

extension DailyRoutineEvaluator {
    static func evaluateWeighIn(
        _ item: RoutineItem,
        dayID: String,
        input: HistoricalAnalytics3DEngine.Input
    ) -> EvaluatedRoutineItem {
        let cal = input.calendar
        let weightReadings = input.measurements.checkIns.compactMap { checkIn -> (Date, Double)? in
            guard let weight = checkIn.readings.first(where: { $0.kind == .weight }) else { return nil }
            return (checkIn.scheduledAt, weight.value)
        }
        if let todayWeight = weightReadings.last(where: {
            DailyHealthSnapshot.dayIdentifier(for: $0.0, calendar: cal) == dayID
        }) {
            return EvaluatedRoutineItem(
                item: item,
                status: .completedAuto,
                detailText: String(format: "%.1f kg logged", todayWeight.1)
            )
        }
        if let cadenceResult = cadenceNotDueStatus(
            item: item,
            lastLoggedAt: weightReadings.map(\.0).max(),
            referenceDate: input.referenceDate,
            calendar: cal
        ) {
            return cadenceResult
        }
        return EvaluatedRoutineItem(item: item, status: .due, detailText: "Log morning weight")
    }

    static func evaluateMeasurements(
        _ item: RoutineItem,
        dayID: String,
        input: HistoricalAnalytics3DEngine.Input
    ) -> EvaluatedRoutineItem {
        let cal = input.calendar
        let tapeDates = input.measurements.checkIns.filter { checkIn in
            !checkIn.progressPhotoIDs.isEmpty
                || checkIn.readings.contains { $0.kind != .weight && $0.kind != .height }
        }.map(\.scheduledAt)
        if tapeDates.contains(where: {
            DailyHealthSnapshot.dayIdentifier(for: $0, calendar: cal) == dayID
        }) {
            return EvaluatedRoutineItem(
                item: item,
                status: .completedAuto,
                detailText: "Measurements logged"
            )
        }
        if let cadenceResult = cadenceNotDueStatus(
            item: item,
            lastLoggedAt: tapeDates.max(),
            referenceDate: input.referenceDate,
            calendar: cal
        ) {
            return cadenceResult
        }
        return EvaluatedRoutineItem(
            item: item,
            status: .due,
            detailText: "Due every \(item.cadenceDays) days"
        )
    }

    static func evaluateMood(
        _ item: RoutineItem,
        dayID: String,
        input: HistoricalAnalytics3DEngine.Input
    ) -> EvaluatedRoutineItem {
        if let mood = input.healthSnapshots.last(where: { $0.id == dayID })?.mood {
            return EvaluatedRoutineItem(
                item: item,
                status: .completedAuto,
                detailText: "Mood \(mood.moodScore)/5 · Energy \(mood.energyScore)/5"
            )
        }
        return EvaluatedRoutineItem(item: item, status: .due, detailText: "Quick 1-tap mood check")
    }
}
