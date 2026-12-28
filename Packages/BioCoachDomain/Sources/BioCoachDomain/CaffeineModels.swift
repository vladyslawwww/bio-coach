public import Foundation

/// Common caffeine sources with typical single-serving defaults (mg).
public enum CaffeineSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case espresso
    case doubleEspresso
    case dripCoffee
    case v60Filter
    case coldBrew
    case matcha
    case tea
    case energyDrink
    case preWorkout
    case custom

    public var id: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .espresso: "Espresso"
        case .doubleEspresso: "Double Espresso"
        case .dripCoffee: "Coffee"
        case .v60Filter: "V60 Filter"
        case .coldBrew: "Cold Brew"
        case .matcha: "Matcha"
        case .tea: "Tea"
        case .energyDrink: "Energy Drink"
        case .preWorkout: "Pre-Workout"
        case .custom: "Custom"
        }
    }

    public var defaultMilligrams: Int {
        switch self {
        case .espresso: 65
        case .doubleEspresso: 130
        case .dripCoffee: 95
        case .v60Filter: 90
        case .coldBrew: 180
        case .matcha: 70
        case .tea: 45
        case .energyDrink: 160
        case .preWorkout: 200
        case .custom: 100
        }
    }

    public var systemImage: String {
        switch self {
        case .espresso, .doubleEspresso: "cup.and.saucer.fill"
        case .dripCoffee, .v60Filter: "mug.fill"
        case .coldBrew: "takeoutbag.and.cup.and.straw.fill"
        case .matcha: "leaf.fill"
        case .tea: "cup.and.saucer"
        case .energyDrink: "bolt.fill"
        case .preWorkout: "flame.fill"
        case .custom: "sparkles"
        }
    }
}

/// User-configurable daily caffeine cap and sleep-protective cutoff time.
public struct CaffeinePolicy: Codable, Equatable, Sendable {
    public static let defaultPolicy = Self(
        uncheckedDailyLimitMg: 400,
        cutoffMinuteOfDay: 840,
        halfLifeHours: 5.0
    )

    public let dailyLimitMg: Int
    /// Local wall-clock minute from midnight (default 840 = 14:00).
    public let cutoffMinuteOfDay: Int
    public let halfLifeHours: Double

    public init(
        dailyLimitMg: Int = 400,
        cutoffMinuteOfDay: Int = 840,
        halfLifeHours: Double = 5.0
    ) throws {
        guard dailyLimitMg > 0 else {
            throw DomainValidationError.nonPositiveAmount(dailyLimitMg)
        }
        guard (0 ..< 1440).contains(cutoffMinuteOfDay) else {
            throw DomainValidationError.invalidScheduledMinute(cutoffMinuteOfDay)
        }
        let clampedHalfLife = min(max(halfLifeHours.isFinite ? halfLifeHours : 5.0, 2.0), 10.0)
        self.dailyLimitMg = dailyLimitMg
        self.cutoffMinuteOfDay = cutoffMinuteOfDay
        self.halfLifeHours = clampedHalfLife
    }

    private init(uncheckedDailyLimitMg: Int, cutoffMinuteOfDay: Int, halfLifeHours: Double) {
        dailyLimitMg = uncheckedDailyLimitMg
        self.cutoffMinuteOfDay = cutoffMinuteOfDay
        self.halfLifeHours = halfLifeHours
    }
}

/// Timestamped caffeine intake entry with source and optional note.
public struct CaffeineIntakeLog: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let milligrams: Int
    public let source: CaffeineSource
    public let customSourceLabel: String?
    public let loggedAt: Date
    public let notes: String?
    public let servingMillilitres: Int?

    public var displaySourceName: String {
        if let customSourceLabel, !customSourceLabel.isEmpty {
            return customSourceLabel
        }
        return source.displayName
    }

    public init(
        id: UUID = UUID(),
        milligrams: Int,
        source: CaffeineSource,
        customSourceLabel: String? = nil,
        loggedAt: Date,
        notes: String? = nil,
        servingMillilitres: Int? = nil
    ) throws {
        guard milligrams > 0 else {
            throw DomainValidationError.nonPositiveAmount(milligrams)
        }
        if let servingMillilitres, !V60Serving.volumes.contains(servingMillilitres) {
            throw DomainValidationError.invalidCaffeineServingVolume(servingMillilitres)
        }
        let trimmedSource = customSourceLabel?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.milligrams = milligrams
        self.source = source
        self.customSourceLabel = trimmedSource?.isEmpty == true ? nil : trimmedSource
        self.loggedAt = loggedAt
        self.servingMillilitres = servingMillilitres
        self.notes = trimmedNotes?.isEmpty == true ? nil : trimmedNotes
    }

    /// Deterministic continuous exponential half-life decay estimate of active caffeine at `targetDate`.
    public func remainingMilligrams(at targetDate: Date, halfLifeHours: Double = 5.0) -> Double {
        let elapsedSeconds = targetDate.timeIntervalSince(loggedAt)
        guard elapsedSeconds >= 0 else { return 0 }
        let safeHalfLife = max(1.0, halfLifeHours)
        let hours = elapsedSeconds / 3600.0
        let remaining = Double(milligrams) * pow(0.5, hours / safeHalfLife)
        return remaining < 1e-6 ? 0 : remaining
    }
}
