public import Foundation
import OSLog
public import SpindleDomain

/// Coordinates strength training draft transitions, persistence, and next-session plans.
@MainActor
public final class TrainingSessionCoordinator {
    public var state: TrainingSessionState {
        willSet { onStateWillChange?() }
        didSet { persistActiveDraft() }
    }

    public var onStateWillChange: (() -> Void)?

    public internal(set) var hasLoadedHistory = false
    var routinePauseSuppressedRecommendation = false

    let repository: any WorkoutSessionRepositoryProtocol
    let planRepository: any TrainingPlanRepositoryProtocol
    let draftRepository: any TrainingDraftRepositoryProtocol
    let logger = Logger(subsystem: "io.github.vladyslawwww.spindle.persistence", category: "training")
    let now: @Sendable () -> Date
    let routinePauseIsActive: @Sendable (Date) async -> Bool
    let makeID: @Sendable () -> UUID
    var startedAt: Date
    var sessionID: UUID
    var loadTask: Task<Void, Never>?
    var directWriteActive = false
    var directWriteWaiters: [CheckedContinuation<Void, Never>] = []
    var suspendedPlan: TrainingPlanSnapshot?

    public init(
        mode: TrainingScreenMode = .live,
        repository: any WorkoutSessionRepositoryProtocol = InMemoryWorkoutSessionRepository(),
        planRepository: any TrainingPlanRepositoryProtocol = InMemoryTrainingPlanRepository(),
        draftRepository: any TrainingDraftRepositoryProtocol = InMemoryTrainingDraftRepository(),
        routinePauseIsActive: @escaping @Sendable (Date) async -> Bool = { _ in false },
        now: @escaping @Sendable () -> Date = Date.init,
        makeID: @escaping @Sendable () -> UUID = UUID.init
    ) {
        state = TrainingSessionState(mode: mode)
        self.repository = repository
        self.planRepository = planRepository
        self.draftRepository = draftRepository
        self.routinePauseIsActive = routinePauseIsActive
        self.now = now
        self.makeID = makeID
        startedAt = now()
        sessionID = makeID()
    }

    public func startWorkout(
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true,
        venueID: String? = nil,
        recommendation: TrainingRecommendation? = nil
    ) {
        guard
            state.mode != .error,
            !state.isSaving,
            !state.isLoading,
            !state.draft.isActive,
            state.pendingConcern == nil,
            state.concernDecision != .pause,
            state.concernDecision != .skip
        else {
            return
        }
        let currentRecommendation = state.recommendation
        if let currentRecommendation {
            suspendedPlan = TrainingPlanSnapshot(
                lastSessionID: state.history.last?.id,
                historyRevision: TrainingHistoryRevision.make(for: state.history),
                feedback: state.feedback,
                recommendation: currentRecommendation,
                isSuggestionKept: state.isSuggestionKept,
                monthlyFee: state.monthlyFee,
                venuePreferences: state.venuePreferences
            )
        }
        let chosen = recommendation ?? currentRecommendation
        sessionID = makeID()
        startedAt = now()
        let selectedVenueID = venueID ?? (isGymVisit ? state.venuePreferences.defaultVenueID : nil)
        state.draft.start(
            isMinimumViableSession: isMinimumViableSession,
            isGymVisit: selectedVenueID != nil || isGymVisit && state.venuePreferences.defaultVenueID == nil,
            venueID: selectedVenueID,
            applying: chosen
        )
        applyLearnedMachineDefault()
        state.finishedPlannedSession = nil
        state.finishedSession = nil
        state.recommendation = nil
        state.isSuggestionKept = false
        state.isOverriding = false
        state.validationMessage = nil
        state.refreshNotice = nil
    }

    public func startPlannedWorkout(
        day: MesocycleDay,
        context: PlannedMesocycleSession,
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true,
        weeklyCompletedSets: [MuscleGroup: Double] = [:],
        remainingDays: [MesocycleDay] = []
    ) {
        guard !state.draft.isActive else { return }
        startWorkout(isMinimumViableSession: isMinimumViableSession, isGymVisit: isGymVisit)
        guard state.draft.isActive else { return }
        state.draft.start(
            plannedDay: day,
            context: context,
            isMinimumViableSession: isMinimumViableSession,
            isGymVisit: state.draft.isGymVisit,
            weeklyCompletedSets: weeklyCompletedSets,
            remainingDays: remainingDays
        )
        applyLearnedMachineDefault()
    }

    public func selectCatalogExercise(_ definition: ExerciseDefinition) {
        guard state.draft.isActive, !state.isSaving else { return }
        state.draft.selectCatalogExercise(definition)
        if state.draft.editingSetID == nil {
            applyLearnedMachineDefault()
        }
    }

    public func applyPlannedSlot(_ slot: PlannedExerciseSlot) {
        guard state.draft.isActive, !state.isSaving, state.draft.editingSetID == nil else { return }
        state.draft.applyPlannedSlot(slot)
        applyLearnedMachineDefault()
    }
}
