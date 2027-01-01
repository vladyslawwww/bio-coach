public import Foundation

/// Label details as recorded at purchase or intake, including units per serving.
public struct SupplementProductLabel: Codable, Equatable, Sendable {
    public let brand: String?
    public let ingredients: [String]

    public init?(brand: String?, ingredients: [String]) {
        let cleanedBrand = brand?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanedIngredients = ingredients.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        guard !cleanedBrand.isEmpty || !cleanedIngredients.isEmpty else { return nil }
        self.brand = cleanedBrand.isEmpty ? nil : cleanedBrand
        self.ingredients = cleanedIngredients
    }
}

/// A completed entry from the user's scheduled supplement routine, preserving what was logged.
public struct SupplementIntakeLog: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let scheduleID: UUID
    public let scheduleName: String
    public let amount: String
    public let unit: String
    public let productLabel: SupplementProductLabel?
    public let loggedAt: Date
    public let source: DataSourceKind

    public init(
        id: UUID = UUID(),
        scheduleID: UUID,
        scheduleName: String,
        amount: String,
        unit: String,
        productLabel: SupplementProductLabel? = nil,
        loggedAt: Date,
        source: DataSourceKind = .manualEntry
    ) throws {
        let name = scheduleName.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedAmount = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw DomainValidationError.emptySupplementName }
        guard !normalizedAmount.isEmpty, !normalizedUnit.isEmpty else {
            throw DomainValidationError.emptySupplementAmount
        }
        self.id = id
        self.scheduleID = scheduleID
        self.scheduleName = name
        self.amount = normalizedAmount
        self.unit = normalizedUnit
        self.productLabel = productLabel
        self.loggedAt = loggedAt
        self.source = source
    }

    /// One planned dose, recorded as taken.
    init(taking schedule: SupplementSchedule, at date: Date) throws {
        try self.init(
            scheduleID: schedule.id,
            scheduleName: schedule.name,
            amount: schedule.amount,
            unit: schedule.unit,
            productLabel: schedule.productLabel,
            loggedAt: date
        )
    }
}
