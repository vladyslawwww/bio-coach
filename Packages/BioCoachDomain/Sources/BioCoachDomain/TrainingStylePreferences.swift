public import Foundation

/// Persistent user training style defaults shared between the BYOK AI coach and FitNotes UI.
/// Once stated (e.g. RIR 0, 4-8 reps, 180s rest), the user never needs to repeat them.
public struct TrainingStylePreferences: Codable, Equatable, Sendable {
    public let preferredRIR: Int
    public let repRangeMin: Int
    public let repRangeMax: Int
    public let defaultRestSeconds: Int
    public let notes: String?
    public let updatedAt: Date

    public init(
        preferredRIR: Int = 2,
        repRangeMin: Int = 8,
        repRangeMax: Int = 12,
        defaultRestSeconds: Int = 90,
        notes: String? = nil,
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) {
        let clampedRIR = max(0, min(preferredRIR, 10))
        let clampedMin = max(1, min(repRangeMin, 50))
        let clampedMax = max(clampedMin, min(repRangeMax, 50))
        self.preferredRIR = clampedRIR
        self.repRangeMin = clampedMin
        self.repRangeMax = clampedMax
        self.defaultRestSeconds = max(15, min(defaultRestSeconds, 600))
        let trimmed = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = trimmed?.isEmpty == true ? nil : trimmed
        self.updatedAt = updatedAt
    }

    public static let standard = Self()

    public var summaryText: String {
        let range = repRangeMin == repRangeMax ? "\(repRangeMin) reps" : "\(repRangeMin)-\(repRangeMax) reps"
        var base = "RIR \(preferredRIR), \(range), \(defaultRestSeconds)s rest"
        if let notes {
            base += " (\(notes))"
        }
        return base
    }
}
