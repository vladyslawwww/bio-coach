import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

extension AppLaunchScenario {
    #if DEBUG
        static var releaseProofFitatuPreview: FitatuCSVImportResult? {
            let csv = """
            Data;Posiłek;Produkt;Kalorie (kcal);Białko (g);Węglowodany (g);Tłuszcze (g)
            08.10.2025;Obiad;Ryż z kurczakiem;680;52;74;16
            """
            do {
                return try FitatuCSVParser(
                    defaultTargetCaloriesKcal: 2400,
                    defaultTargetProteinGrams: 170
                ).parse(csv)
            } catch {
                return nil
            }
        }
    #endif

    static func sampleDashboardSnapshot(lowEnergy: Bool) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: fixtureDayId,
            day: fixtureDayStart,
            steps: lowEnergy ? 4200 : 9200,
            activeEnergyKcal: lowEnergy ? 280 : 590,
            sleep: SleepRecord(durationHours: lowEnergy ? 5.8 : 7.8, bedtimeHour24: lowEnergy ? 24.0 : 22.4),
            nutrition: DailyNutrition(
                caloriesKcal: 2350,
                proteinGrams: 168,
                carbsGrams: 245,
                fatGrams: 72,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 170,
                source: .fitatuViaHealthKit
            ),
            mood: MoodCheckIn(
                moodScore: lowEnergy ? 2 : 4,
                energyScore: lowEnergy ? 2 : 4,
                stressScore: lowEnergy ? 4 : 2
            ),
            heart: HeartMetrics(restingHeartRateBpm: 54.0, hrvMilliseconds: 65.0),
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
    }

    static func sampleShortNightSnapshot() -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: fixtureDayId,
            day: fixtureDayStart,
            steps: 9200,
            activeEnergyKcal: 590,
            sleep: SleepRecord(durationHours: 5.5, bedtimeHour24: 22.4),
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
    }
}
