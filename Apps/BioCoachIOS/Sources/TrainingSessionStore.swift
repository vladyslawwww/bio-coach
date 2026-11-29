import BioCoachDomain
import BioCoachPersistence
import Foundation
import OSLog
import SwiftUI

/// View model for logging strength sessions and explaining the next-session target.
@MainActor
final class TrainingSessionStore: ObservableObject {
    enum Mode: Equatable {
        case live
        case offline
        case error
    }

    @Published private(set) var mode: Mode
    @Published var isActive = false
    @Published private(set) var isMinimumViableSession = false
    @Published var sets: [ExerciseSetLog] = []
    @Published var editingSetID: UUID?
    @Published private(set) var history: [WorkoutSession] = []
    @Published private(set) var finishedSession: WorkoutSession?
    @Published var recommendation: TrainingRecommendation?
    @Published var isOverriding = false
    @Published var isSuggestionKept = false
    @Published var validationMessage: String?

    @Published var exerciseName = "Back Squat"
    @Published var loadKg: Double = 60
    @Published var reps = 8
    @Published var rir = 2
    @Published var mindMuscleConnection = 3
    @Published var perceivedTension = 3
    @Published var soreness = 2
    @Published var energy = 4
    @Published var overrideLoadKg: Double = 0
    @Published var overrideReps = 8
    @Published var monthlyFee: Double = 0

    static let localRepository = FileWorkoutSessionRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/workouts.json")
    )

    private let repository: any WorkoutSessionRepositoryProtocol
    private let logger = Logger(subsystem: "dev.biocoach.ios", category: "training")
    private var startedAt = Date()
    private var sessionID = UUID()
    private var isSaving = false
    var deletedSet: (set: ExerciseSetLog, index: Int)?

    init(
        scenario: AppLaunchScenario = .training,
        repository: (any WorkoutSessionRepositoryProtocol)? = nil
    ) {
        if let repository {
            self.repository = repository
        } else if scenario == .empty {
            self.repository = Self.localRepository
        } else {
            self.repository = InMemoryWorkoutSessionRepository()
        }
        switch scenario {
        case .trainingOffline:
            mode = .offline
        case .trainingError:
            mode = .error
        default:
            mode = .live
        }
    }

    var feedback: TrainingRecoveryFeedback {
        TrainingRecoveryFeedback(soreness: soreness, energy: energy)
    }

    var canUndoDelete: Bool {
        deletedSet != nil
    }

    var currencyCode: String {
        Locale.current.currency?.identifier ?? "USD"
    }

    var gymROI: GymMembershipROI {
        let now = Date()
        let period = Calendar.current.dateInterval(of: .month, for: now)
            ?? DateInterval(start: now, duration: 86400)
        return GymMembershipROI.from(
            sessions: history,
            monthlyFee: monthlyFee,
            currencyCode: currencyCode,
            period: period
        )
    }

    func loadHistory() async {
        guard mode != .error else {
            return
        }
        do {
            history = try await repository.fetchAll()
            refreshRecommendationFromHistory()
        } catch {
            logger.error("Training history load failed: \(error.localizedDescription, privacy: .public)")
            mode = .error
        }
    }

    func retry() async {
        mode = .live
        recommendation = nil
        await loadHistory()
    }

    func startWorkout(isMinimumViableSession: Bool) {
        sessionID = UUID()
        sets = []
        editingSetID = nil
        deletedSet = nil
        finishedSession = nil
        recommendation = nil
        isSuggestionKept = false
        isOverriding = false
        validationMessage = nil
        startedAt = Date()
        self.isMinimumViableSession = isMinimumViableSession
        isActive = true
    }

    func finishWorkout() async {
        guard isActive, !sets.isEmpty, !isSaving else {
            return
        }
        isSaving = true
        defer { isSaving = false }
        let session = WorkoutSession(
            id: sessionID,
            startedAt: startedAt,
            durationMinutes: elapsedMinutes(),
            sets: sets,
            isMinimumViableSession: isMinimumViableSession,
            source: .manualEntry
        )
        do {
            try await repository.upsert(session)
            history = try await repository.fetchAll()
            let exercise = sets.first?.exerciseName
            recommendation = TrainingProgressionEngine.recommend(
                history: history,
                exerciseName: exercise,
                feedback: feedback,
                isMinimumViableSession: isMinimumViableSession
            )
            syncOverrideDefaults()
            finishedSession = session
            isActive = false
            sets = []
            editingSetID = nil
            deletedSet = nil
            isOverriding = false
            validationMessage = nil
        } catch {
            logger.error("Training session save failed: \(error.localizedDescription, privacy: .public)")
            validationMessage = "Could not save the session. Your sets are still here."
        }
    }

    func discardWorkout() {
        isActive = false
        sets = []
        editingSetID = nil
        deletedSet = nil
        finishedSession = nil
        validationMessage = nil
        isOverriding = false
        isSuggestionKept = false
    }

    private func elapsedMinutes() -> Int {
        max(1, Int(Date().timeIntervalSince(startedAt) / 60))
    }
}
