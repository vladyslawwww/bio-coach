public import Foundation

/// User-configured access status for one membership at one training venue.
public enum VenueMembershipEligibility: String, Codable, Equatable, Sendable {
    case eligible
    case ineligible
    case uncertain
}

/// A user-owned membership and its recurring cost.
public struct GymMembershipProfile: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var monthlyFee: Double
    public var currencyCode: String

    public init(id: String, name: String, monthlyFee: Double, currencyCode: String) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.monthlyFee = monthlyFee.isFinite ? max(0, monthlyFee) : 0
        self.currencyCode = currencyCode
    }
}

/// A user-configured training venue and the equipment available there.
public struct TrainingVenueProfile: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var equipment: [String]
    public var smallestPlateKg: Double?
    public var equipmentCategory: TrainingEquipment?
    public var eligibilityByMembershipID: [String: VenueMembershipEligibility]
    /// Stable local equipment identities; optional so older preference files still decode.
    public var machines: [GymMachineProfile]?
    public var swapPreferences: [GymMachineSwapPreference]?

    public init(
        id: String,
        name: String,
        equipment: [String] = [],
        equipmentCategory: TrainingEquipment? = nil,
        smallestPlateKg: Double? = nil,
        eligibilityByMembershipID: [String: VenueMembershipEligibility] = [:],
        machines: [GymMachineProfile] = [],
        swapPreferences: [GymMachineSwapPreference] = []
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.equipment = equipment
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        self.equipmentCategory = equipmentCategory
        self.smallestPlateKg = smallestPlateKg
        self.eligibilityByMembershipID = eligibilityByMembershipID
        self.machines = machines
        self.swapPreferences = swapPreferences
    }
}

/// Local preferences for memberships, venues, exploration, and equipment adaptation.
public struct TrainingVenuePreferences: Codable, Equatable, Sendable {
    public var memberships: [GymMembershipProfile]
    public var venues: [TrainingVenueProfile]
    public var defaultMembershipID: String?
    public var defaultVenueID: String?
    /// Suggest one alternate venue every N completed sessions. Zero disables exploration.
    public var explorationFrequencySessions: Int
    public var suggestsTrials: Bool
    public var adaptsToVenueEquipment: Bool
    /// Reusable locally saved exercises; optional for older preference snapshots.
    public var exerciseLibrary: [TrainingExerciseDefinition]?
    /// User-ranked public demo channels; no link is shown unless its exercise match is verified.
    public var preferredDemoSources: [String]?

    public init(
        memberships: [GymMembershipProfile] = [],
        venues: [TrainingVenueProfile] = [],
        defaultMembershipID: String? = nil,
        defaultVenueID: String? = nil,
        explorationFrequencySessions: Int = 0,
        suggestsTrials: Bool = false,
        adaptsToVenueEquipment: Bool = true,
        exerciseLibrary: [TrainingExerciseDefinition]? = nil,
        preferredDemoSources: [String]? = nil
    ) {
        self.memberships = memberships
        self.venues = venues
        self.defaultMembershipID = defaultMembershipID
        self.defaultVenueID = defaultVenueID
        self.explorationFrequencySessions = max(0, explorationFrequencySessions)
        self.suggestsTrials = suggestsTrials
        self.adaptsToVenueEquipment = adaptsToVenueEquipment
        self.exerciseLibrary = exerciseLibrary
        self.preferredDemoSources = preferredDemoSources
    }

    /// Returns an optional exploration suggestion without mutating the configured default.
    public func optionalTrialVenue(afterCompletedSessions count: Int) -> TrainingVenueProfile? {
        guard
            suggestsTrials,
            explorationFrequencySessions > 0,
            count > 0,
            count.isMultiple(of: explorationFrequencySessions),
            let defaultVenueID,
            venues.contains(where: { $0.id == defaultVenueID })
        else {
            return nil
        }
        return venues.first { venue in
            guard venue.id != defaultVenueID else { return false }
            guard let defaultMembershipID else { return true }
            return venue.eligibilityByMembershipID[defaultMembershipID] != .ineligible
        }
    }
}

public extension GymMembershipROI {
    /// Counts visits explicitly confirmed for this membership in the half-open period.
    static func from(
        sessions: [WorkoutSession],
        membership: GymMembershipProfile,
        period: DateInterval
    ) -> GymMembershipROI {
        let visits = sessions.count { session in
            session.isGymVisit
                && session.startedAt >= period.start
                && session.startedAt < period.end
                && session.confirmedEligibleMembershipIDs.contains(membership.id)
        }
        return GymMembershipROI(
            monthlyFee: membership.monthlyFee,
            currencyCode: membership.currencyCode,
            visitsInPeriod: visits
        )
    }
}
