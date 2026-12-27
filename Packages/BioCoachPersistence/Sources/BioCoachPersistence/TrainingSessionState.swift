public import BioCoachDomain
public import Foundation

/// Connectivity and load status for the strength training screen.
public enum TrainingScreenMode: Equatable, Sendable {
    case live
    case offline
    case error
}

/// Complete observable state snapshot for the strength training workflow.
public struct TrainingSessionState: Equatable, Sendable {
    public var mode: TrainingScreenMode
    public var draft: TrainingDraftState
    public var restTimer: RestTimer?
    public var history: [WorkoutSession]
    public var finishedSession: WorkoutSession?
    public var finishedPlannedSession: PlannedMesocycleSession?
    public var recommendation: TrainingRecommendation?
    public var overrideDraft: TrainingOverrideDraft
    public var isOverriding: Bool
    public var isSuggestionKept: Bool
    public var isLoading: Bool
    public var isSaving: Bool
    public var validationMessage: String?
    public var refreshNotice: String?
    public var soreness: Int
    public var energy: Int
    public var monthlyFee: Double
    public var venuePreferences: TrainingVenuePreferences
    public var pendingConcern: TrainingConcern?
    public var concernDecision: TrainingConcernDecision?
    public var concernDecisionDate: Date?

    public init(
        mode: TrainingScreenMode = .live,
        draft: TrainingDraftState = TrainingDraftState(),
        restTimer: RestTimer? = nil,
        history: [WorkoutSession] = [],
        finishedSession: WorkoutSession? = nil,
        recommendation: TrainingRecommendation? = nil,
        overrideDraft: TrainingOverrideDraft = TrainingOverrideDraft(),
        isOverriding: Bool = false,
        isSuggestionKept: Bool = false,
        isLoading: Bool = false,
        isSaving: Bool = false,
        validationMessage: String? = nil,
        refreshNotice: String? = nil,
        soreness: Int = 2,
        energy: Int = 4,
        monthlyFee: Double = 0,
        venuePreferences: TrainingVenuePreferences = TrainingVenuePreferences(),
        pendingConcern: TrainingConcern? = nil,
        concernDecision: TrainingConcernDecision? = nil,
        concernDecisionDate: Date? = nil
    ) {
        self.mode = mode
        self.draft = draft
        self.restTimer = restTimer
        self.history = history
        self.finishedSession = finishedSession
        self.recommendation = recommendation
        self.overrideDraft = overrideDraft
        self.isOverriding = isOverriding
        self.isSuggestionKept = isSuggestionKept
        self.isLoading = isLoading
        self.isSaving = isSaving
        self.validationMessage = validationMessage
        self.refreshNotice = refreshNotice
        self.soreness = soreness
        self.energy = energy
        self.monthlyFee = monthlyFee
        self.venuePreferences = venuePreferences
        self.pendingConcern = pendingConcern
        self.concernDecision = concernDecision
        self.concernDecisionDate = concernDecisionDate
    }

    public var feedback: TrainingRecoveryFeedback {
        TrainingRecoveryFeedback(soreness: soreness, energy: energy)
    }

    public var canUndoDelete: Bool {
        draft.canUndoDelete
    }

    public func gymROI(
        now: Date,
        calendar: Calendar = .current,
        currencyCode: String
    ) -> GymMembershipROI {
        let period = calendar.dateInterval(of: .month, for: now)
            ?? DateInterval(start: now, duration: 86400)
        let selectedMembership = venuePreferences.memberships.first {
            $0.id == venuePreferences.defaultMembershipID
        }
        if let selectedMembership {
            return GymMembershipROI.from(
                sessions: history,
                membership: selectedMembership,
                period: period
            )
        }
        return GymMembershipROI.from(
            sessions: history,
            monthlyFee: monthlyFee,
            currencyCode: currencyCode,
            period: period
        )
    }
}
