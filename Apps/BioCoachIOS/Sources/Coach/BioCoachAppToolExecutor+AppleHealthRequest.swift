import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

struct AppleHealthSampleRequest {
    let type: String
    let start: Date
    let end: Date
    let limit: Int

    var isCharacteristic: Bool {
        AppleHealthKitDataSource.coachCharacteristicIdentifiers.contains(type)
    }

    var isMedicationList: Bool {
        type == AppleHealthKitDataSource.coachMedicationIdentifier
    }

    var approvalMessage: String {
        if isMedicationList {
            return "Share your selected Apple Health medications with your AI provider?\n\n" + type
        }
        if isCharacteristic {
            return "Share this Apple Health characteristic with your AI provider?\n\n" + type
        }
        return "Share up to \(limit) Apple Health samples with your AI provider?\n\n"
            + "\(type)\n\(start.ISO8601Format()) through \(end.ISO8601Format())"
    }
}

extension BioCoachAppToolExecutor {
    func appleHealthSampleRequest(_ arguments: [String: BYOKJSONValue]) -> AppleHealthSampleRequest? {
        let end = arguments["end"].map { appleHealthDate($0.stringValue) } ?? health.now()
        guard
            let type = arguments["type"]?.stringValue,
            AppleHealthKitDataSource.coachSampleIdentifiers.contains(type),
            let end
        else { return nil }
        let start = arguments["start"].map { appleHealthDate($0.stringValue) }
            ?? health.calendar.date(byAdding: .day, value: -7, to: end)
        let limit = arguments["limit"].map(\.intValue) ?? 30
        guard let start, start < end, let limit, (1 ... 100).contains(limit) else { return nil }
        return AppleHealthSampleRequest(type: type, start: start, end: end, limit: limit)
    }

    func appleHealthDate(_ text: String?) -> Date? {
        guard let text else { return nil }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) {
            return date
        }
        formatter.formatOptions.insert(.withFractionalSeconds)
        if let date = formatter.date(from: text) {
            return date
        }
        guard
            text.count == 10,
            let day = parseDay(text),
            DailyHealthSnapshot.dayIdentifier(for: day, calendar: health.calendar) == text
        else { return nil }
        return health.calendar.startOfDay(for: day)
    }
}
