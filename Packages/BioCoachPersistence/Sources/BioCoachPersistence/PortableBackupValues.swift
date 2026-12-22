import BioCoachDomain
import Foundation

struct PortableMachine: Codable {
    let venueID: String
    let machine: GymMachineProfile
}

struct PortableMachinePhotoReference: Codable {
    let venueID: String
    let machineID: String
}

struct PortableProgressPhotoReference: Codable {
    let checkInID: UUID
    let photoID: UUID
    let capturedAt: Date
}

struct PortableMeasurementSchedule: Codable {
    let weekdays: [Int]
    let minuteOfDay: Int
    let includesProgressPhoto: Bool

    init(_ schedule: MeasurementCheckInSchedule) {
        weekdays = schedule.weekdays.sorted()
        minuteOfDay = schedule.minuteOfDay
        includesProgressPhoto = schedule.includesProgressPhoto
    }
}

struct PortableTrainingVenueSettings: Codable {
    let defaultMembershipID: String?
    let defaultVenueID: String?
    let explorationFrequencySessions: Int
    let suggestsTrials: Bool
    let adaptsToVenueEquipment: Bool
    let preferredDemoSources: [String]?

    init(_ preferences: TrainingVenuePreferences) {
        defaultMembershipID = preferences.defaultMembershipID
        defaultVenueID = preferences.defaultVenueID
        explorationFrequencySessions = preferences.explorationFrequencySessions
        suggestsTrials = preferences.suggestsTrials
        adaptsToVenueEquipment = preferences.adaptsToVenueEquipment
        preferredDemoSources = preferences.preferredDemoSources
    }
}

struct PortableManualDailyCheckIn: Codable, Equatable {
    let id: String
    let day: Date
    let sleep: SleepRecord?
    let nutrition: PortableManualNutrition?
    let mood: MoodCheckIn?

    init(_ snapshot: DailyHealthSnapshot) {
        id = snapshot.id
        day = snapshot.day
        sleep = snapshot.sleep
        nutrition = snapshot.nutrition.flatMap { value in
            value.source == .manualEntry ? PortableManualNutrition(value) : nil
        }
        mood = snapshot.mood
    }
}

struct PortableManualNutrition: Codable, Equatable {
    let caloriesKcal: Int
    let proteinGrams: Double
    let carbsGrams: Double
    let fatGrams: Double
    let targetCaloriesKcal: Int
    let targetProteinGrams: Double
    let reportedFields: [NutritionField]

    init(_ nutrition: DailyNutrition) {
        caloriesKcal = nutrition.caloriesKcal
        proteinGrams = nutrition.proteinGrams
        carbsGrams = nutrition.carbsGrams
        fatGrams = nutrition.fatGrams
        targetCaloriesKcal = nutrition.targetCaloriesKcal
        targetProteinGrams = nutrition.targetProteinGrams
        reportedFields = nutrition.reportedFields.sorted { $0.rawValue < $1.rawValue }
    }

    func restored() -> DailyNutrition {
        DailyNutrition(
            caloriesKcal: caloriesKcal,
            proteinGrams: proteinGrams,
            carbsGrams: carbsGrams,
            fatGrams: fatGrams,
            targetCaloriesKcal: targetCaloriesKcal,
            targetProteinGrams: targetProteinGrams,
            source: .manualEntry,
            reportedFields: Set(reportedFields)
        )
    }
}
