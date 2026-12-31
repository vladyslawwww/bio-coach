public import Foundation

/// Persistent user training style defaults shared between the BYOK AI coach and FitNotes UI.
/// Once stated (e.g. RIR 0, 4-8 reps, 180s rest), the user never needs to repeat them.
public struct TrainingStylePreferences: Codable, Equatable, Sendable {
    public enum Category: String, Codable, Equatable, Sendable, CaseIterable {
        case compoundStrength = "compound_strength"
        case compoundHypertrophy = "compound_hypertrophy"
        case isolationStrength = "isolation_strength"
        case isolationHypertrophy = "isolation_hypertrophy"
    }

    public struct Prescription: Codable, Equatable, Sendable {
        public let rir: Int
        public let minReps: Int
        public let maxReps: Int
        public let restSeconds: Int

        public init(rir: Int, minReps: Int, maxReps: Int, restSeconds: Int) {
            self.rir = min(max(rir, 0), 10)
            self.minReps = min(max(minReps, 1), 50)
            self.maxReps = min(max(maxReps, self.minReps), 50)
            self.restSeconds = min(max(restSeconds, 15), 600)
        }

        public var summary: String {
            "RIR \(rir), \(minReps)-\(maxReps) reps, \(restSeconds)s rest"
        }
    }

    public let categories: [Category: Prescription]?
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
        updatedAt: Date = Date(timeIntervalSince1970: 0),
        categories: [Category: Prescription]? = nil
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
        self.categories = categories
    }

    public static let standard = Self()

    public func prescription(for category: Category?) -> Prescription {
        if let category, let preset = categories?[category] {
            return preset
        }
        return Prescription(
            rir: preferredRIR, minReps: repRangeMin, maxReps: repRangeMax, restSeconds: defaultRestSeconds
        )
    }

    public var summaryText: String {
        let range = repRangeMin == repRangeMax ? "\(repRangeMin) reps" : "\(repRangeMin)-\(repRangeMax) reps"
        var base = "RIR \(preferredRIR), \(range), \(defaultRestSeconds)s rest"
        if let notes {
            base += " (\(notes))"
        }
        for category in Category.allCases {
            if let prescription = categories?[category] {
                base += "; \(category.rawValue): \(prescription.summary)"
            }
        }
        return base
    }
}
