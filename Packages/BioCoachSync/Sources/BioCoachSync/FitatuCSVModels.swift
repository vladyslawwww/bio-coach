public import BioCoachDomain
public import Foundation

/// Normalized daily nutrition parsed from a Fitatu CSV export and tagged as `.fitatuImport`.
public struct FitatuDailyNutrition: Identifiable, Codable, Equatable, Sendable {
    /// Canonical calendar day identifier (`yyyy-MM-dd`) matching `DailyHealthSnapshot.id`.
    public let id: String
    /// Normalized start-of-day UTC date matching `id`.
    public let day: Date
    /// Aggregated daily nutrition totals tagged with `DataSourceKind.fitatuImport`.
    public let nutrition: DailyNutrition
    /// Number of CSV rows contributing to this calendar day.
    public let rowCount: Int

    public init(id: String, day: Date, nutrition: DailyNutrition, rowCount: Int = 1) {
        self.id = id
        self.day = day
        self.nutrition = nutrition
        self.rowCount = max(1, rowCount)
    }

    /// Wraps this imported day as a `DailyHealthSnapshot` for `HealthSnapshotMerger`.
    public func asDailyHealthSnapshot(timeZone: TimeZone = .gmt) -> DailyHealthSnapshot {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let parts = utc.dateComponents([.year, .month, .day], from: day)
        var local = utc
        local.timeZone = timeZone
        return DailyHealthSnapshot(
            id: id,
            day: local.date(from: parts) ?? day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: nutrition
        )
    }
}

/// Whether the CSV contains one summary row per day or itemized meal/product rows.
public enum FitatuCSVGranularity: String, Codable, Equatable, Sendable {
    case dailySummary
    case itemizedMeals
}

/// Reason a single CSV data row was rejected while parsing a Fitatu export.
public enum FitatuCSVRejectionReason: Error, Equatable, Sendable {
    case wrongColumnCount(expected: Int, actual: Int)
    case invalidDate(String)
    case invalidNumber(field: String, value: String)
    case negativeValue(field: String, value: String)

    public var summary: String {
        switch self {
        case let .wrongColumnCount(expected, actual):
            "Expected \(expected) columns, found \(actual)."
        case let .invalidDate(value):
            "Unrecognized date '\(value)'."
        case let .invalidNumber(field, value):
            "Invalid \(field) value '\(value)'."
        case let .negativeValue(field, value):
            "Negative \(field) value '\(value)' is not allowed."
        }
    }
}

/// Details for a malformed row skipped during Fitatu CSV parsing.
public struct FitatuCSVRejectedRow: Identifiable, Equatable, Sendable {
    public let lineNumber: Int
    public let reason: FitatuCSVRejectionReason

    public var id: Int {
        lineNumber
    }

    public init(lineNumber: Int, reason: FitatuCSVRejectionReason) {
        self.lineNumber = lineNumber
        self.reason = reason
    }
}

/// File-level failure preventing a Fitatu CSV from being parsed.
public enum FitatuCSVParserError: Error, Equatable, Sendable {
    case emptyFile
    case unreadableEncoding
    case missingRequiredColumns([String])

    public var summary: String {
        switch self {
        case .emptyFile:
            "The selected file is empty."
        case .unreadableEncoding:
            "The selected file could not be read as UTF-8 CSV text."
        case let .missingRequiredColumns(columns):
            "Missing required Fitatu columns: \(columns.joined(separator: ", "))."
        }
    }
}

/// Parsed preview and normalized daily nutrition payload returned by `FitatuCSVParser`.
public struct FitatuCSVImportResult: Equatable, Sendable {
    public let days: [FitatuDailyNutrition]
    public let rejectedRows: [FitatuCSVRejectedRow]
    public let granularity: FitatuCSVGranularity
    public let deduplicatedDateCount: Int

    public init(
        days: [FitatuDailyNutrition],
        rejectedRows: [FitatuCSVRejectedRow],
        granularity: FitatuCSVGranularity,
        deduplicatedDateCount: Int = 0
    ) {
        self.days = days
        self.rejectedRows = rejectedRows
        self.granularity = granularity
        self.deduplicatedDateCount = max(0, deduplicatedDateCount)
    }

    /// Snapshot representations ready for `HealthSnapshotMerger`.
    public var snapshots: [DailyHealthSnapshot] {
        days.map { $0.asDailyHealthSnapshot() }
    }
}
