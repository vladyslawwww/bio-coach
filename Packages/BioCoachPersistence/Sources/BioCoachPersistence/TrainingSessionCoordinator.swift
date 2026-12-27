public import BioCoachDomain
public import Foundation
import OSLog

/// Coordinates strength training draft transitions, persistence, and next-session plans.
@MainActor
public final class TrainingSessionCoordinator {
    public var state: TrainingSessionState {
        willSet { onStateWillChange?() }
    }

    public var onStateWillChange: (() -> Void)?

    public internal(set) var hasLoadedHistory = false

    let repository: any WorkoutSessionRepositoryProtocol
    let planRepository: any TrainingPlanRepositoryProtocol
    let logger = Logger(subsystem: "dev.biocoach.persistence", category: "training")
    private let now: @Sendable () -> Date
    private let makeID: @Sendable () -> UUID
    private var startedAt: Date
    private var sessionID: UUID
    var loadTask: Task<Void, Never>?
    var suspendedPlan: TrainingPlanSnapshot?

    public init(
        mode: TrainingScreenMode = .live,
        repository: any WorkoutSessionRepositoryProtocol = InMemoryWorkoutSessionRepository(),
        planRepository: any TrainingPlanRepositoryProtocol = InMemoryTrainingPlanRepository(),
        now: @escaping @Sendable () -> Date = Date.init,
        makeID: @escaping @Sendable () -> UUID = UUID.init
    ) {
        state = TrainingSessionState(mode: mode)
        self.repository = repository
        self.planRepository = planRepository
        self.now = now
        self.makeID = makeID
        startedAt = now()
        sessionID = makeID()
    }

    public func startWorkout(
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true
    ) {
        guard state.mode != .error, !state.isSaving, !state.isLoading, !state.draft.isActive else {
            return
        }
        let chosen = state.recommendation
        if let chosen {
            suspendedPlan = TrainingPlanSnapshot(
                lastSessionID: state.history.last?.id,
                feedback: state.feedback,
                recommendation: chosen,
                isSuggestionKept: state.isSuggestionKept,
                monthlyFee: state.monthlyFee
            )
        }
        sessionID = makeID()
        startedAt = now()
        state.draft.start(
            isMinimumViableSession: isMinimumViableSession,
            isGymVisit: isGymVisit,
            applying: chosen
        )
        state.finishedSession = nil
        state.recommendation = nil
        state.isSuggestionKept = false
        state.isOverriding = false
        state.validationMessage = nil
        state.refreshNotice = nil
    }

    public func startPlannedWorkout(
        day: MesocycleDay,
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true,
        weeklyCompletedSets: [MuscleGroup: Double] = [:],
        remainingDays: [MesocycleDay] = []
    ) {
        guard state.mode != .error, !state.isSaving, !state.isLoading, !state.draft.isActive else {
            return
        }
        sessionID = makeID()
        startedAt = now()
        state.draft.start(
            plannedDay: day,
            isMinimumViableSession: isMinimumViableSession,
            isGymVisit: isGymVisit,
            weeklyCompletedSets: weeklyCompletedSets,
            remainingDays: remainingDays
        )
        state.finishedSession = nil
        state.recommendation = nil
        state.isSuggestionKept = false
        state.isOverriding = false
        state.validationMessage = nil
        state.refreshNotice = nil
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

    public func discardWorkout() {
        guard !state.isSaving else {
            return
        }
        state.draft.discard()
        state.finishedSession = nil
        state.validationMessage = nil
        state.refreshNotice = nil
        state.isOverriding = false
        restoreSuspendedPlanIfPresent()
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
        case .negativeLoad:
            return "Load cannot be negative."
        case .nonPositiveReps:
            return "Reps must be at least 1."
        case .outOfRange:
            return "Check RIR, MMC, and tension values."
        }
    }
}
