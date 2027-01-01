public import Foundation
public import SpindleDomain

/// Looks for links between what the user does and how the next day goes, without a network or an AI model.
///
/// Many pairs are compared, and some always match by luck. A link is reported only when it covers enough
/// days, is large enough to notice, and stays unlikely after counting every pair that was tried.
public struct PatternFinder: Sendable {
    /// Equal inputs give equal patterns, whatever happened today.
    public struct Input: Equatable, Sendable {
        public let snapshots: [DailyHealthSnapshot]
        public let sessions: [WorkoutSession]
        public let caffeine: [CaffeineIntakeLog]
        /// Start of today, which is left out because it is not over yet.
        public let today: Date
        public let calendar: Calendar

        public init(
            snapshots: [DailyHealthSnapshot],
            sessions: [WorkoutSession],
            caffeine: [CaffeineIntakeLog],
            now: Date,
            calendar: Calendar
        ) {
            let today = calendar.startOfDay(for: now)
            self.snapshots = snapshots.filter { $0.day < today }
            self.sessions = sessions.filter { $0.startedAt < today }
            self.caffeine = caffeine.filter { $0.loggedAt < today }
            self.today = today
            self.calendar = calendar
        }
    }

    static let minimumDays = 28
    static let minimumGroup = 10
    static let minimumCorrelation = 0.3
    /// Accepted share of chance findings among everything reported.
    static let falseDiscoveryRate = 0.05

    public init() {}

    /// The strongest link first.
    public func patterns(in input: Input) -> [CorrelationFinding] {
        let days = PatternDays(input)
        let tested = PatternHabit.allCases.flatMap { habit in
            habit.outcomes.compactMap { PatternComparison(habit: habit, outcome: $0, days: days) }
        }
        return Self.unlikelyByChance(tested)
            .filter(\.isNoticeable)
            .sorted { (abs($1.correlation), $0.id) < (abs($0.correlation), $1.id) }
            .map(\.finding)
    }

    /// Benjamini-Hochberg: the more pairs are tried, the stronger each one has to be.
    private static func unlikelyByChance(_ tested: [PatternComparison]) -> [PatternComparison] {
        let ranked = tested.sorted { $0.chance < $1.chance }
        let passing = ranked.indices.last {
            ranked[$0].chance <= falseDiscoveryRate * Double($0 + 1) / Double(ranked.count)
        }
        return passing.map { Array(ranked[...$0]) } ?? []
    }
}
