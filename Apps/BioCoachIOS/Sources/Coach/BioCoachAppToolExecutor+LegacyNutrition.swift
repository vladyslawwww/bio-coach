import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func toolLogNutrition(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let date = args["date"].map { appleHealthDate($0.stringValue) } ?? health.currentDayStart
        guard let date, date <= health.now() else {
            return errorOutcome(
                tool: "log_nutrition",
                message: "Provide a valid local date, today or earlier."
            )
        }
        let dayID = DailyHealthSnapshot.dayIdentifier(for: date, calendar: health.calendar)
        let previousManual = health.manualByDayId[dayID]
        let record = updatedManualNutrition(args, previous: previousManual, dayID: dayID, date: date)
        guard
            record.nutrition != nil,
            await health.restoreManualCheckIn(dayID: dayID, previous: record)
        else {
            return errorOutcome(tool: "log_nutrition", message: "Could not save manual nutrition.")
        }
        let undo = encodeUndoPayload(
            prefix: "restore_daily_checkin",
            value: DailyCheckInUndoSnapshot(dayID: dayID, previousManual: previousManual)
        )
        return BYOKToolExecutionOutcome(
            output: .object([
                "ok": .bool(true),
                "date": .string(dayID),
                "is_partial_day": .bool(record.nutrition?.isPartialDay == true || dayID == health
                    .currentDayId),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_nutrition",
                title: "Logged nutrition",
                detail: dayID,
                isMutation: true,
                undoPayload: undo
            )
        )
    }

    func updatedManualNutrition(
        _ args: [String: BYOKJSONValue],
        previous: DailyHealthSnapshot?,
        dayID: String,
        date: Date
    ) -> DailyHealthSnapshot {
        var draft = HealthCheckInDraft(from: previous)
        if let cal = args["calories"]?.intValue {
            draft.caloriesText = String(cal)
        }
        if let pro = args["protein_g"]?.doubleValue {
            draft.proteinText = String(pro)
        }
        if let carbs = args["carbs_g"]?.doubleValue {
            draft.carbsText = String(carbs)
        }
        if let fat = args["fat_g"]?.doubleValue {
            draft.fatText = String(fat)
        }
        draft.isPartialNutritionDay = args["is_partial_day"]?.boolValue ?? draft.isPartialNutritionDay
        let prior = previous?.nutrition
        let target = if dayID == health.currentDayId {
            health.todayNutritionTarget
        } else {
            prior.map {
                NutritionDailyTarget(caloriesKcal: $0.targetCaloriesKcal, proteinGrams: $0.targetProteinGrams)
            }
        }
        return DailyHealthSnapshot(
            id: dayID,
            day: health.calendar.startOfDay(for: date),
            steps: previous?.steps ?? 0,
            activeEnergyKcal: previous?.activeEnergyKcal ?? 0,
            sleep: previous?.sleep,
            nutrition: draft.makeManualNutrition(target: target),
            mood: previous?.mood,
            workouts: previous?.workouts ?? [],
            importedActivities: previous?.importedActivities ?? [],
            heart: previous?.heart,
            hasMeasuredSteps: previous?.hasMeasuredSteps,
            hasMeasuredActiveEnergy: previous?.hasMeasuredActiveEnergy
        )
    }
}
