public import Foundation

/// A gym the user set up, and the equipment there.
public struct TrainingVenueProfile: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var equipment: [String]
    public var smallestPlateKg: Double?
    public var machines: [GymMachineProfile]

    public init(
        id: String,
        name: String,
        equipment: [String] = [],
        smallestPlateKg: Double? = nil,
        machines: [GymMachineProfile] = []
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.equipment = equipment
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        self.smallestPlateKg = smallestPlateKg
        self.machines = machines
    }
}

/// The user's gyms, what they cost, and exercises they added.
public struct GymSettings: Codable, Equatable, Sendable {
    public var venues: [TrainingVenueProfile]
    public var defaultVenueID: String?
    public var exerciseLibrary: [TrainingExerciseDefinition]
    public private(set) var monthlyFee: Double

    public init(
        venues: [TrainingVenueProfile] = [],
        defaultVenueID: String? = nil,
        exerciseLibrary: [TrainingExerciseDefinition] = [],
        monthlyFee: Double = 0
    ) {
        self.venues = venues
        self.defaultVenueID = defaultVenueID
        self.exerciseLibrary = exerciseLibrary
        self.monthlyFee = Self.validFee(monthlyFee)
    }

    public mutating func setMonthlyFee(_ fee: Double) {
        monthlyFee = Self.validFee(fee)
    }

    private static func validFee(_ fee: Double) -> Double {
        fee.isFinite ? max(0, fee) : 0
    }
}

public extension GymMembershipROI {
    /// Counts gym visits inside the half-open interval `[period.start, period.end)` and the cost of each.
    static func from(
        sessions: [WorkoutSession],
        monthlyFee: Double,
        currencyCode: String,
        period: DateInterval
    ) -> GymMembershipROI {
        let visits = sessions.count { session in
            session.isGymVisit && session.startedAt >= period.start && session.startedAt < period.end
        }
        return GymMembershipROI(
            monthlyFee: monthlyFee, currencyCode: currencyCode, visitsInPeriod: visits
        )
    }
}
