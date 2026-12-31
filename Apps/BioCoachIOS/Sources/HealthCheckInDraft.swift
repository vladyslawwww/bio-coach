import BioCoachDomain
import Foundation

/// Mutable form draft for manual daily check-in (mood ratings + optional manual nutrition).
struct HealthCheckInDraft: Equatable, Sendable {
    var mood: Int = 4
    var energy: Int = 4
    var stress: Int = 2
    var tags: [String] = []
    var sleepHoursText: String = ""
    var sleepBedtimeText: String = ""
    var caloriesText: String = ""
    var proteinText: String = ""
    var carbsText: String = ""
    var fatText: String = ""
    var isPartialNutritionDay: Bool?

    init(
        mood: Int = 4,
        energy: Int = 4,
        stress: Int = 2,
        tags: [String] = [],
        sleepHoursText: String = "",
        sleepBedtimeText: String = "",
        caloriesText: String = "",
        proteinText: String = "",
        carbsText: String = "",
        fatText: String = ""
    ) {
        self.mood = mood
        self.energy = energy
        self.stress = stress
        self.tags = tags
        self.sleepHoursText = sleepHoursText
        self.sleepBedtimeText = sleepBedtimeText
        self.caloriesText = caloriesText
        self.proteinText = proteinText
        self.carbsText = carbsText
        self.fatText = fatText
    }

    init(from manualSnapshot: DailyHealthSnapshot?) {
        guard let manualSnapshot else {
            self.init()
            return
        }
        let manualNutrition = manualSnapshot.nutrition?.source == .manualEntry
            ? manualSnapshot.nutrition
            : nil
        self.init(
            mood: manualSnapshot.mood?.moodScore ?? 4,
            energy: manualSnapshot.mood?.energyScore ?? 4,
            stress: manualSnapshot.mood?.stressScore ?? 2,
            tags: manualSnapshot.mood?.tags ?? [],
            sleepHoursText: manualSnapshot.sleep.map { Self.formatMacro($0.durationHours) } ?? "",
            sleepBedtimeText: manualSnapshot.sleep.map { Self.formatMacro($0.bedtimeHour24) } ?? "",
            caloriesText: manualNutrition.filterReported(.calories).map { "\($0.caloriesKcal)" } ?? "",
            proteinText: manualNutrition.filterReported(.protein)
                .map { Self.formatMacro($0.proteinGrams) } ?? "",
            carbsText: manualNutrition.filterReported(.carbohydrates)
                .map { Self.formatMacro($0.carbsGrams) } ?? "",
            fatText: manualNutrition.filterReported(.fat).map { Self.formatMacro($0.fatGrams) } ?? ""
        )
        isPartialNutritionDay = manualNutrition?.isPartialDay
    }

    func makeManualSleep() -> SleepRecord? {
        guard
            let hours = Double(sleepHoursText.trimmingCharacters(in: .whitespacesAndNewlines)),
            let bedtime = Double(sleepBedtimeText.trimmingCharacters(in: .whitespacesAndNewlines)),
            hours.isFinite,
            bedtime.isFinite,
            (0 ... 24).contains(hours),
            (0 ... 48).contains(bedtime)
        else { return nil }
        return SleepRecord(durationHours: hours, bedtimeHour24: bedtime)
    }

    func makeManualSnapshot(
        id: String,
        day: Date,
        target: NutritionDailyTarget? = nil
    ) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: id,
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: makeManualSleep(),
            nutrition: makeManualNutrition(target: target),
            mood: MoodCheckIn(moodScore: mood, energyScore: energy, stressScore: stress, tags: tags),
            workouts: [],
            heart: nil,
            hasMeasuredSteps: false,
            hasMeasuredActiveEnergy: false
        )
    }

    func parseNonNegativeInt(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Int(trimmed) else {
            return nil
        }
        return max(0, value)
    }

    func parseNonNegativeDouble(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Double(trimmed) else {
            return nil
        }
        return max(0, value)
    }

    private static func formatMacro(_ value: Double) -> String {
        if value.rounded() == value {
            return "\(Int(value))"
        }
        return String(format: "%.1f", value)
    }
}

private extension DailyNutrition? {
    func filterReported(_ field: NutritionField) -> DailyNutrition? {
        flatMap { $0.reportedFields.contains(field) ? $0 : nil }
    }
}
