public import Foundation

/// User-entered health context. Values preserve the reported unit and lab range.
public struct CoachHealthRecord: Codable, Equatable, Identifiable, Sendable {
    public enum Category: String, Codable, Equatable, Sendable {
        case biomarker
        case injury
        case lifestyle
        case outcome
        case reassessment
    }

    public struct Quantity: Codable, Equatable, Sendable {
        public let value: Double
        public let unit: String
        public let lowerReference: Double?
        public let upperReference: Double?

        public init(value: Double, unit: String, lowerReference: Double?, upperReference: Double?) throws {
            guard
                value.isFinite, !unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                lowerReference?.isFinite != false, upperReference?.isFinite != false,
                lowerReference ?? -.infinity <= upperReference ?? .infinity
            else { throw DomainValidationError.invalidCoachHealthRecord }
            self.value = value
            self.unit = unit
            self.lowerReference = lowerReference
            self.upperReference = upperReference
        }
    }

    public struct Adherence: Codable, Equatable, Sendable {
        public let completed: Int
        public let planned: Int

        public init(completed: Int, planned: Int) throws {
            guard planned > 0, (0 ... planned).contains(completed) else {
                throw DomainValidationError.invalidCoachHealthRecord
            }
            self.completed = completed
            self.planned = planned
        }

        public var rate: Double {
            Double(completed) / Double(planned)
        }
    }

    public let id: UUID
    public let category: Category
    public let name: String
    public let recordedAt: Date
    public let quantity: Quantity?
    public let notes: String?
    public let relatedMovements: [String]
    public let triggers: [String]
    public let phase: String?
    public let adherence: Adherence?
    public let baseline: Quantity?
    public let nextReview: Date?

    public init(
        id: UUID,
        category: Category,
        name: String,
        recordedAt: Date,
        quantity: Quantity? = nil,
        notes: String? = nil,
        relatedMovements: [String] = [],
        triggers: [String] = [],
        phase: String? = nil,
        adherence: Adherence? = nil,
        baseline: Quantity? = nil,
        nextReview: Date? = nil
    ) throws {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            !cleanedName.isEmpty, category != .biomarker || quantity != nil,
            nextReview.map({ $0 >= recordedAt }) != false, baseline == nil || category == .outcome
        else { throw DomainValidationError.invalidCoachHealthRecord }
        self.id = id
        self.category = category
        self.name = cleanedName
        self.recordedAt = recordedAt
        self.quantity = quantity
        self.notes = notes
        self.relatedMovements = relatedMovements
        self.triggers = triggers
        self.phase = phase
        self.adherence = adherence
        self.baseline = baseline
        self.nextReview = nextReview
    }
}
