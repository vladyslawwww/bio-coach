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
    public var restTimer: RestTimerState
    public var history: [WorkoutSession]
    public var finishedSession: WorkoutSession?
    public var recommendation: TrainingRecommendation?
    public var overrideDraft: TrainingOverrideDraft
    public var isOverriding: Bool
    public var isSuggestionKept: Bool
    public var isLoading: Bool
    public var isSaving: Bool
    public var validationMessage: String?
    public var refreshNotice: String?
    public var errorMessage: String?
    public var soreness: Int
    public var energy: Int
    public var monthlyFee: Double

    public init(
        mode: TrainingScreenMode = .live,
        draft: TrainingDraftState = TrainingDraftState(),
        restTimer: RestTimerState = RestTimerState(),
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
        errorMessage: String? = nil,
        soreness: Int = 2,
        energy: Int = 4,
        monthlyFee: Double = 0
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
        self.errorMessage = errorMessage
        self.soreness = soreness
        self.energy = energy
        self.monthlyFee = monthlyFee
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
        return GymMembershipROI.from(
            sessions: history,
            monthlyFee: monthlyFee,
            currencyCode: currencyCode,
            period: period
        )
    }
}
