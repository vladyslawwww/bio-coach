import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Lagged health patterns")
struct HealthPatternTests {
    @Test("FAC-2 compares next-day RIR and same-exercise strength changes")
    func sleepAndNutrition() throws {
        let loads = [100.0, 110, 121, 133.1, 133.1, 133.1, 133.1]
        let snapshots = try loads.indices.map { index in
            let day = date(index)
            let lift = try ExerciseSetLog(
                exerciseName: "Squat",
                loadKg: loads[index],
                reps: 5,
                rir: index < 4 ? 0 : 2,
                mindMuscleConnection: 4,
                perceivedTension: 4
            )
            let secondLift = try ExerciseSetLog(
                exerciseName: "Bench Press",
                loadKg: loads[index] / 2,
                reps: 8,
                rir: index < 4 ? 2 : 4,
                mindMuscleConnection: 4,
                perceivedTension: 4
            )
            return DailyHealthSnapshot(
                id: String(index),
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                sleep: SleepRecord(durationHours: 7, bedtimeHour24: index < 3 ? 24 : 23),
                nutrition: DailyNutrition(
                    caloriesKcal: 2000,
                    proteinGrams: index < 3 ? 150 : 75,
                    carbsGrams: 200,
                    fatGrams: 70,
                    targetCaloriesKcal: 2000,
                    targetProteinGrams: 150
                ),
                workouts: [WorkoutSession(startedAt: day, durationMinutes: 30, sets: [lift, secondLift])]
            )
        }
        let findings = engine.analyzeHealthPatterns(snapshots: snapshots.reversed())
        let rir = try #require(findings.first { $0.id == "late-bedtime-rir" })
        let protein = try #require(findings.first { $0.id == "protein-strength" })
        #expect(rir.sampleSize == 6)
        #expect(rir.effectDelta == -2)
        #expect(protein.sampleSize == 6)
        #expect(abs(protein.effectDelta - 0.10) < 0.0001)
        #expect(engine.analyzeHealthPatterns(snapshots: Array(snapshots.dropLast())).isEmpty)
    }

    @Test("FAC-2 compares mood and stress with workout logging on the following day")
    func checkInPatterns() {
        let snapshots = (0 ... 6).map { index in
            let day = date(index)
            let workouts = index > 3 ? [WorkoutSession(startedAt: day, durationMinutes: 30, sets: [])] : []
            return DailyHealthSnapshot(
                id: String(index),
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                mood: MoodCheckIn(
                    moodScore: index < 3 ? 2 : 4,
                    energyScore: 3,
                    stressScore: index < 3 ? 4 : 2
                ),
                workouts: workouts
            )
        }
        let findings = engine.analyzeHealthPatterns(snapshots: snapshots)
        #expect(Set(findings.map(\.id)) == ["low-mood-training", "high-stress-training"])
        #expect(findings.allSatisfy { $0.effectDelta == 1 && $0.sampleSize == 6 })

        let withGap = snapshots.filter { $0.id != "3" }
        #expect(engine.analyzeHealthPatterns(snapshots: withGap).isEmpty)
    }

    private var engine: CausalityCorrelationEngine {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return CausalityCorrelationEngine(calendar: calendar)
    }

    private func date(_ day: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(day) * 86400)
    }
}
