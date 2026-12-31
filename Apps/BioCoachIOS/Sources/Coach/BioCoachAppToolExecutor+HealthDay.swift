import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func healthDayJSON(_ snap: DailyHealthSnapshot, currentDayID: String) -> BYOKJSONValue {
        let nutrition = snap.nutrition
        let sleep = snap.sleep
        let mood = snap.mood
        var row: [String: BYOKJSONValue] = [
            "day": .string(snap.id),
            "steps": snap.measuredSteps.map { .number(Double($0)) } ?? .null,
            "active_energy_kcal": snap.measuredActiveEnergyKcal.map { .number(Double($0)) } ?? .null,
            "sleep_hours": sleep.map { .number($0.durationHours) } ?? .null,
            "sleep_bedtime_local": localBedtime(sleep?.bedtimeHour24),
            "sleep_onset": sleep?.onsetAt.map { .string($0.ISO8601Format()) } ?? .null,
            "sleep_last_asleep_at": sleep?.lastAsleepAt.map { .string($0.ISO8601Format()) } ?? .null,
            "sleep_source_bundle": sleep?.sourceBundle.map(BYOKJSONValue.string) ?? .null,
            "hrv_ms": snap.hrvMilliseconds.map(BYOKJSONValue.number) ?? .null,
            "rhr_bpm": snap.restingHeartRateBpm.map(BYOKJSONValue.number) ?? .null,
            "nutrition_source": nutrition.map { .string($0.source.rawValue) } ?? .null,
            "is_partial_day": .bool(snap.id == currentDayID || nutrition?.isPartialDay == true),
        ]
        if let stages = sleep?.stageTotals {
            row["sleep_stage_minutes"] = .object([
                "core": .number(stages.coreMinutes),
                "deep": .number(stages.deepMinutes),
                "rem": .number(stages.remMinutes),
                "awake": .number(stages.awakeMinutes),
            ])
        }
        if let nutrition {
            func reported(_ field: NutritionField, _ value: Double) -> BYOKJSONValue {
                nutrition.reportedFields.contains(field) ? .number(value) : .null
            }
            row["calories"] = reported(.calories, Double(nutrition.caloriesKcal))
            row["protein_g"] = reported(.protein, nutrition.proteinGrams)
            row["carbs_g"] = reported(.carbohydrates, nutrition.carbsGrams)
            row["fat_g"] = reported(.fat, nutrition.fatGrams)
        }
        row["mood"] = mood.map { .number(Double($0.moodScore)) } ?? .null
        row["energy"] = mood.map { .number(Double($0.energyScore)) } ?? .null
        row["stress"] = mood.map { .number(Double($0.stressScore)) } ?? .null
        row["tags"] = .array((mood?.tags ?? []).map(BYOKJSONValue.string))
        return .object(row)
    }

    private func localBedtime(_ recordedHour: Double?) -> BYOKJSONValue {
        guard let recordedHour, recordedHour.isFinite else { return .null }
        let hour = recordedHour.truncatingRemainder(dividingBy: 24)
        let minutes = (Int((hour * 60).rounded()) + 1440) % 1440
        return .string(String(format: "%02d:%02d", minutes / 60, minutes % 60))
    }

    func readSchedule() async -> BYOKToolExecutionOutcome {
        let plans = await loadPlansSafe()
        let items: [BYOKJSONValue] = plans.map { plan in
            .object([
                "id": .string(plan.id.uuidString),
                "kind": .string(plan.activityKind.rawValue),
                "start": .string(ISO8601DateFormatter().string(from: plan.startDate)),
                "duration_minutes": .number(Double(plan.durationMinutes)),
            ])
        }
        return BYOKToolExecutionOutcome(
            output: .object(["schedule": .array(items)]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_schedule",
                title: "Read schedule",
                detail: "\(items.count) planned"
            )
        )
    }
}
