public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for the active next-session recommendation and recovery inputs.
public protocol TrainingPlanRepositoryProtocol: Sendable {
    func save(_ plan: TrainingPlanSnapshot?) async throws
    func load() async throws -> TrainingPlanSnapshot?
    func saveCoachingTrial(_ trial: CoachingTrial) async throws
}

public extension TrainingPlanRepositoryProtocol {
    func saveCoachingTrial(_ trial: CoachingTrial) async throws {
        let current = try await load()
        try await save(TrainingPlanSnapshot(
            lastSessionID: current?.lastSessionID,
            historyRevision: current?.historyRevision,
            feedback: current?.feedback ?? TrainingRecoveryFeedback(soreness: 3, energy: 3),
            recommendation: current?.recommendation,
            isSuggestionKept: current?.isSuggestionKept ?? false,
            monthlyFee: current?.monthlyFee ?? 0,
            venuePreferences: current?.venuePreferences,
            pendingConcern: current?.pendingConcern,
            concernDecision: current?.concernDecision,
            concernDecisionDate: current?.concernDecisionDate,
            coachingTrial: trial,
            goalConfiguration: current?.goalConfiguration,
            goalStrategyState: current?.goalStrategyState
        ))
    }
}

/// Deterministic in-memory training plan store for tests, previews, and scenarios.
public actor InMemoryTrainingPlanRepository: TrainingPlanRepositoryProtocol {
    private var snapshot: TrainingPlanSnapshot?

    public init(initial: TrainingPlanSnapshot? = nil) {
        snapshot = initial
    }

    public func save(_ plan: TrainingPlanSnapshot?) async throws {
        guard let plan else { snapshot = nil; return }
        snapshot = TrainingPlanSnapshot(
            lastSessionID: plan.lastSessionID,
            historyRevision: plan.historyRevision,
            feedback: plan.feedback,
            recommendation: plan.recommendation,
            isSuggestionKept: plan.isSuggestionKept,
            monthlyFee: plan.monthlyFee,
            venuePreferences: plan.venuePreferences,
            pendingConcern: plan.pendingConcern,
            concernDecision: plan.concernDecision,
            concernDecisionDate: plan.concernDecisionDate,
            coachingTrial: plan.coachingTrial ?? snapshot?.coachingTrial,
            goalConfiguration: plan.goalConfiguration ?? snapshot?.goalConfiguration,
            goalStrategyState: plan.goalStrategyState ?? snapshot?.goalStrategyState
        )
    }

    public func load() async throws -> TrainingPlanSnapshot? {
        snapshot
    }

    public func saveCoachingTrial(_ trial: CoachingTrial) async throws {
        snapshot = TrainingPlanSnapshot(
            lastSessionID: snapshot?.lastSessionID,
            historyRevision: snapshot?.historyRevision,
            feedback: snapshot?.feedback ?? TrainingRecoveryFeedback(soreness: 3, energy: 3),
            recommendation: snapshot?.recommendation,
            isSuggestionKept: snapshot?.isSuggestionKept ?? false,
            monthlyFee: snapshot?.monthlyFee ?? 0,
            venuePreferences: snapshot?.venuePreferences,
            pendingConcern: snapshot?.pendingConcern,
            concernDecision: snapshot?.concernDecision,
            concernDecisionDate: snapshot?.concernDecisionDate,
            coachingTrial: trial,
            goalConfiguration: snapshot?.goalConfiguration,
            goalStrategyState: snapshot?.goalStrategyState
        )
    }
}

/// Atomically persists the latest training plan snapshot on this device.
public actor FileTrainingPlanRepository: TrainingPlanRepositoryProtocol {
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func save(_ plan: TrainingPlanSnapshot?) throws {
        guard let plan else {
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
            return
        }
        let current = try load()
        let saved = TrainingPlanSnapshot(
            lastSessionID: plan.lastSessionID,
            historyRevision: plan.historyRevision,
            feedback: plan.feedback,
            recommendation: plan.recommendation,
            isSuggestionKept: plan.isSuggestionKept,
            monthlyFee: plan.monthlyFee,
            venuePreferences: plan.venuePreferences,
            pendingConcern: plan.pendingConcern,
            concernDecision: plan.concernDecision,
            concernDecisionDate: plan.concernDecisionDate,
            coachingTrial: plan.coachingTrial ?? current?.coachingTrial,
            goalConfiguration: plan.goalConfiguration ?? current?.goalConfiguration,
            goalStrategyState: plan.goalStrategyState ?? current?.goalStrategyState
        )
        let data = try JSONEncoder().encode(saved)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    public func load() throws -> TrainingPlanSnapshot? {
        do {
            let data = try Data(contentsOf: file)
            return try JSONDecoder().decode(TrainingPlanSnapshot.self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    public func saveCoachingTrial(_ trial: CoachingTrial) throws {
        let current = try load()
        let updated = TrainingPlanSnapshot(
            lastSessionID: current?.lastSessionID,
            historyRevision: current?.historyRevision,
            feedback: current?.feedback ?? TrainingRecoveryFeedback(soreness: 3, energy: 3),
            recommendation: current?.recommendation,
            isSuggestionKept: current?.isSuggestionKept ?? false,
            monthlyFee: current?.monthlyFee ?? 0,
            venuePreferences: current?.venuePreferences,
            pendingConcern: current?.pendingConcern,
            concernDecision: current?.concernDecision,
            concernDecisionDate: current?.concernDecisionDate,
            coachingTrial: trial,
            goalConfiguration: current?.goalConfiguration,
            goalStrategyState: current?.goalStrategyState
        )
        try save(updated)
    }
}
