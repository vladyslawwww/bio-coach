import BioCoachDomain
import Foundation

/// Mutable form draft for manual daily check-in (mood ratings + optional validated manual nutrition).
struct HealthCheckInDraft: Equatable, Sendable {
    var mood: Int = 4
    var energy: Int = 4
    var stress: Int = 2
    var caloriesText: String = ""
    var proteinText: String = ""
    var carbsText: String = ""
    var fatText: String = ""

    private static let defaultTargetCalories = 2400
    private static let defaultTargetProtein = 160.0

    init(
        mood: Int = 4,
        energy: Int = 4,
        stress: Int = 2,
        caloriesText: String = "",
        proteinText: String = "",
        carbsText: String = "",
        fatText: String = ""
    ) {
        self.mood = mood
        self.energy = energy
        self.stress = stress
        self.caloriesText = caloriesText
        self.proteinText = proteinText
        self.carbsText = carbsText
        self.fatText = fatText
    }

    init(from manualSnapshot: DailyHealthSnapshot?, locale: Locale = .current) {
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
            caloriesText: manualNutrition?.measuredCaloriesKcal.map { "\($0)" } ?? "",
            proteinText: manualNutrition?.measuredProteinGrams
                .map { NutritionDisplayFormatter.formatDecimal($0, locale: locale) } ?? "",
            carbsText: manualNutrition?.measuredCarbsGrams
                .map { NutritionDisplayFormatter.formatDecimal($0, locale: locale) } ?? "",
            fatText: manualNutrition?.measuredFatGrams
                .map { NutritionDisplayFormatter.formatDecimal($0, locale: locale) } ?? ""
        )
    }

    func buildManualNutrition(
        locale: Locale = .current
    ) -> Result<DailyNutrition?, HealthCheckInValidationError> {
        do {
            let calories = try NutritionInputParser.parseCalories(caloriesText, locale: locale)
            let protein = try NutritionInputParser.parseMacro(
                proteinText,
                fieldName: "Protein",
                locale: locale
            )
            let carbs = try NutritionInputParser.parseMacro(carbsText, fieldName: "Carbs", locale: locale)
            let fat = try NutritionInputParser.parseMacro(fatText, fieldName: "Fat", locale: locale)
            guard calories != nil || protein != nil || carbs != nil || fat != nil else {
                return .success(nil)
            }
            return .success(
                DailyNutrition(
                    measuredCaloriesKcal: calories,
                    measuredProteinGrams: protein,
                    measuredCarbsGrams: carbs,
                    measuredFatGrams: fat,
                    targetCaloriesKcal: Self.defaultTargetCalories,
                    targetProteinGrams: Self.defaultTargetProtein,
                    source: .manualEntry
                )
            )
        } catch let error as HealthCheckInValidationError {
            return .failure(error)
        } catch {
            return .failure(HealthCheckInValidationError(message: "Enter valid nutrition numbers."))
        }
    }

    func buildManualSnapshot(
        id: String,
        day: Date,
        locale: Locale = .current
    ) -> Result<DailyHealthSnapshot, HealthCheckInValidationError> {
        buildManualNutrition(locale: locale).map { nutrition in
            DailyHealthSnapshot(
                id: id,
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                sleep: nil,
                nutrition: nutrition,
                mood: MoodCheckIn(moodScore: mood, energyScore: energy, stressScore: stress),
                workouts: [],
                heart: nil,
                hasMeasuredSteps: false,
                hasMeasuredActiveEnergy: false
            )
        }
    }
}
