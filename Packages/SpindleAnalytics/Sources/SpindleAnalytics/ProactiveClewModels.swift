/// Kind of proactive insight surfaced by the deterministic coaching signal engine.
public enum ProactiveSignalKind: String, Equatable, Sendable {
    case calendarConflict
    case recoveryAdjustment
    case progressPlateau
    case weekPlanning
    case pattern
}

/// A single actionable proactive nudge surfaced without spending API tokens until accepted.
public struct ProactiveClewSignal: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: ProactiveSignalKind
    public let title: String
    public let detail: String
    public let prompt: String
    public let priority: Int
    /// The pattern behind it, so the user can hide that one.
    public let patternID: String?

    public init(
        id: String,
        kind: ProactiveSignalKind,
        title: String,
        detail: String,
        prompt: String,
        priority: Int,
        patternID: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.detail = detail
        self.prompt = prompt
        self.priority = priority
        self.patternID = patternID
    }
}

/// Deterministic summary of recent lifting progression, and plateaus.
public struct TrainingProgressReport: Equatable, Sendable {
    public let sessionsLast14Days: Int
    public let workingSetsLast7Days: Int
    public let progressingExercises: [String]
    public let stalledExercises: [String]

    public init(
        sessionsLast14Days: Int,
        workingSetsLast7Days: Int,
        progressingExercises: [String],
        stalledExercises: [String]
    ) {
        self.sessionsLast14Days = sessionsLast14Days
        self.workingSetsLast7Days = workingSetsLast7Days
        self.progressingExercises = progressingExercises
        self.stalledExercises = stalledExercises
    }
}
