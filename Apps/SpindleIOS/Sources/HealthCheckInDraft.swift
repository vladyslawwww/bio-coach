import Foundation
import SpindleDomain

/// Mutable form draft for the manual daily check-in: mood, energy, stress and sleep.
struct HealthCheckInDraft: Equatable, Sendable {
    var mood: Int = 4
    var energy: Int = 4
    var stress: Int = 2
    var tags: [String] = []
    var sleepHoursText: String = ""
    var sleepBedtimeText: String = ""
    /// Totals typed in for the day before food was logged item by item. A check-in must not erase them.
    private var nutrition: DailyNutrition?

    init(
        mood: Int = 4,
        energy: Int = 4,
        stress: Int = 2,
        tags: [String] = [],
        sleepHoursText: String = "",
        sleepBedtimeText: String = ""
    ) {
        self.mood = mood
        self.energy = energy
        self.stress = stress
        self.tags = tags
        self.sleepHoursText = sleepHoursText
        self.sleepBedtimeText = sleepBedtimeText
    }

    init(from manualSnapshot: DailyHealthSnapshot?) {
        guard let manualSnapshot else {
            self.init()
            return
        }
        self.init(
            mood: manualSnapshot.mood?.moodScore ?? 4,
            energy: manualSnapshot.mood?.energyScore ?? 4,
            stress: manualSnapshot.mood?.stressScore ?? 2,
            tags: manualSnapshot.mood?.tags ?? [],
            sleepHoursText: manualSnapshot.sleep.map { Self.format($0.durationHours) } ?? "",
            sleepBedtimeText: manualSnapshot.sleep.map { Self.format($0.bedtimeHour24) } ?? ""
        )
        nutrition = manualSnapshot.nutrition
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

    func makeManualSnapshot(id: String, day: Date) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: id,
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: makeManualSleep(),
            nutrition: nutrition,
            mood: MoodCheckIn(moodScore: mood, energyScore: energy, stressScore: stress, tags: tags),
            workouts: [],
            heart: nil,
            hasMeasuredSteps: false,
            hasMeasuredActiveEnergy: false
        )
    }

    private static func format(_ value: Double) -> String {
        if value.rounded() == value {
            return "\(Int(value))"
        }
        return String(format: "%.1f", value)
    }
}
