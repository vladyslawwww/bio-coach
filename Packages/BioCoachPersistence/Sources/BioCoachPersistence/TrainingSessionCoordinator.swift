public import BioCoachDomain
public import Foundation
import OSLog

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
    private let draftRepository: any TrainingDraftRepositoryProtocol
    let logger = Logger(subsystem: "dev.biocoach.persistence", category: "training")
    let now: @Sendable () -> Date
    let routinePauseIsActive: @Sendable (Date) async -> Bool
    private let makeID: @Sendable () -> UUID
    private var startedAt: Date
    private var sessionID: UUID
    var loadTask: Task<Void, Never>?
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
        state.finishedSession = nil
        state.recommendation = nil
        state.isSuggestionKept = false
        state.isOverriding = false
        state.validationMessage = nil
        state.refreshNotice = nil
    }

    public func startRestTimer(duration: TimeInterval) {
        state.restTimer = .started(duration: duration, at: now())
    }

    public func skipRestTimer() {
        state.restTimer = nil
    }

    func restoreActiveDraft() {
        do {
            guard let snapshot = try draftRepository.load() else { return }
            sessionID = snapshot.sessionID
            startedAt = snapshot.startedAt
            state.draft = snapshot.draft
            state.restTimer = snapshot.restTimer
        } catch {
            logger.error("Training draft restore failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func persistActiveDraft() {
        do {
            guard state.draft.isActive else {
                guard hasLoadedHistory else { return }
                try draftRepository.clear()
                return
            }
            try draftRepository.save(TrainingDraftSnapshot(
                draft: state.draft,
                restTimer: state.restTimer,
                sessionID: sessionID,
                startedAt: startedAt
            ))
        } catch {
            logger.error("Training draft persistence failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    public func logSet() {
        guard !state.isSaving else {
            return
        }
        do {
            try state.draft.logSet(newID: makeID())
            state.validationMessage = nil
        } catch {
            state.validationMessage = validationText(for: error)
        }
    }

    /// Keeps captured sets and proposes the highest-priority unfinished work that fits.
    public func shortenWorkout(
        remainingMinutes: Int,
        plannedExercises: [TrainingExercisePlan]
    ) {
        guard state.draft.isActive, !state.isSaving else { return }
        state.draft.shorten(remainingMinutes: remainingMinutes, plannedExercises: plannedExercises)
        state.validationMessage = nil
    }

    public func editSet(_ set: ExerciseSetLog) {
        guard !state.isSaving else {
            return
        }
        state.draft.beginEditing(set)
    }

    public func deleteSet(_ set: ExerciseSetLog) {
        guard !state.isSaving else {
            return
        }
        state.draft.deleteSet(id: set.id)
        state.validationMessage = nil
    }

    public func undoDelete() {
        guard !state.isSaving else {
            return
        }
        state.draft.undoDelete()
    }

    public func discardWorkout() async {
        guard !state.isSaving else {
            return
        }
        state.draft.discard()
        state.finishedSession = nil
        state.validationMessage = nil
        state.refreshNotice = nil
        state.isOverriding = false
        await restoreSuspendedPlanIfPresent()
    }

    public func finishWorkout() async {
        guard state.draft.isActive, !state.draft.sets.isEmpty, !state.isSaving else {
            return
        }
        state.isSaving = true
        defer { state.isSaving = false }
        let session = WorkoutSession(
            id: sessionID,
            startedAt: startedAt,
            durationMinutes: max(1, Int(now().timeIntervalSince(startedAt) / 60)),
            sets: state.draft.sets,
            isMinimumViableSession: state.draft.isMinimumViableSession,
            isGymVisit: state.draft.isGymVisit,
            venueID: state.draft.venueID,
            confirmedEligibleMembershipIDs: state.draft.confirmedEligibleMembershipIDs,
            isShortened: state.draft.isShortened,
            source: .manualEntry
        )
        do {
            try await repository.upsert(session)
        } catch {
            logger.error("Training session save failed: \(error.localizedDescription, privacy: .public)")
            state.validationMessage = "Could not save the session. Your sets are still here."
            return
        }
        await completeCommittedSession(session)
    }

    private func validationText(for error: any Error) -> String {
        guard let validation = error as? DomainValidationError else {
            return "Check the set values and try again."
        }
        switch validation {
        case .emptyExerciseName:
            return "Add an exercise name first."
        case .emptyRecoveryReminderAction:
            return "Add a recovery action description first."
        case .invalidRoutinePauseRange, .incompleteRoutinePauseProposal:
            return "Review the routine pause dates and try again."
        case .negativeLoad:
            return "Load cannot be negative."
        case .nonPositiveReps:
            return "Reps must be at least 1."
        case .outOfRange:
            return "Check RIR, MMC, and tension values."
        case .invalidNutritionTargetAgreement:
            return "Nutrition targets and daily bounds must be positive and consistent."
        case .nonPositiveAmount, .emptyRoutineAnchorID, .emptySupplementName, .emptySupplementAmount,
             .invalidScheduledMinute, .incompleteSupplementProposal, .waterRoutineNotConfigured,
             .supplementScheduleNotConfigured, .supplementProposalNotFound, .staleSupplementProposal,
             .routinePauseProposalNotFound,
             .invalidMeasurementSchedule, .invalidBodyMeasurement, .invalidMeasurementSelection:
            return "Check the routine details and try again."
        case .invalidMembershipEvidence, .invalidVenueBookingIdentity:
            return "Check the public source and booking details and try again."
        }
    }

    private func applyLearnedMachineDefault() {
        guard
            let venueID = state.draft.venueID,
            let venue = state.venuePreferences.venues.first(where: { $0.id == venueID }) else { return }
        let exerciseID = TrainingExerciseIdentity.id(for: state.draft.exerciseName)
        guard
            let preference = venue.swapPreferences?.first(where: {
                $0.exerciseID == exerciseID && $0.isDefault
            }),
            let machine = venue.machines?.first(where: { $0.id == preference.replacementMachineID })
        else { return }
        state.draft.exerciseName = machine.exerciseName
        state.draft.exerciseID = machine.exerciseID ?? exerciseID
        state.draft.machineID = machine.id
        state.draft.swapOriginMachineID = preference.originalMachineID
        state.draft.swapOriginExerciseID = exerciseID
        applyMachineTarget(machine: machine, venueID: venueID)
    }
}
