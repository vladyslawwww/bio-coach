import BioCoachDomain
import BioCoachPersistence
import Foundation

struct PortableMachinePreview: Decodable {
    let machine: GymMachineProfile
}

struct PortableMeasurementSchedulePreview: Decodable {
    let weekdays: [Int]
    let minuteOfDay: Int
}

struct PortableDailyCheckInPreview: Decodable {
    let mood: MoodCheckIn?
    let sleep: SleepRecord?
    let nutrition: PortableDailyNutritionPreview?
}

struct PortableDailyNutritionPreview: Decodable {
    let caloriesKcal: Int
    let proteinGrams: Double
}

extension PortableBackupViewModel {
    func preview(for record: PortableBackup.Record) -> String {
        switch record.category {
        case .profile:
            profilePreview(for: record)
        case .settings:
            settingsPreview(for: record)
        case .plans:
            planPreview(for: record)
        case .logs:
            logPreview(for: record)
        case .gyms:
            gymPreview(for: record)
        case .equipment:
            equipmentPreview(for: record)
        case .exercises:
            exercisePreview(for: record)
        }
    }

    func decode<Value: Decodable>(_ record: PortableBackup.Record, as type: Value.Type) -> Value? {
        guard
            let payload = record.fields["payload"],
            let data = Data(base64Encoded: payload)
        else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(type, from: data)
        } catch {
            return nil
        }
    }
}
