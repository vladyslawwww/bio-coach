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
        /// Runs and other cardio logged in Spindle. Mobility and walks leave a day a rest day.
        public let cardio: [ConditioningSession]
        public let caffeine: [CaffeineIntakeLog]
        /// Start of today, which is left out because it is not over yet.
        public let today: Date
        public let calendar: Calendar

        public init(
            snapshots: [DailyHealthSnapshot],
            sessions: [WorkoutSession],
            cardio: [ConditioningSession],
            caffeine: [CaffeineIntakeLog],
            now: Date,
            calendar: Calendar
        ) {
            let today = calendar.startOfDay(for: now)
            let clock = DayClock(calendar: calendar)
            self.snapshots = snapshots.filter { clock.day(of: $0) < clock.day(of: today) }
            self.sessions = sessions.filter { $0.startedAt < today }
            self.cardio = cardio.filter { $0.startedAt < today && $0.isTraining }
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

    /// The data changes daily, and a chance link comes and goes. A real one was there on each of these
    /// earlier
    /// days too.
    private static let earlierScans = [2, 4, 6, 8, 10, 12, 14]

    public init() {}

    /// The strongest link first.
    public func patterns(in input: Input) -> [CorrelationFinding] {
        let days = PatternDays(input)
        let today = DayClock(calendar: input.calendar).day(of: input.today)
        var found = Self.links(in: days)
        for count in Self.earlierScans where !found.isEmpty {
            let before = Self.links(in: days.earlier(by: count, than: today))
            found.removeAll { link in
                // mutant-equivalent: Only noticeable, nonzero correlations reach this comparison.
                !before.contains { $0.id == link.id && ($0.correlation > 0) == (link.correlation > 0) }
            }
        }
        return found.sorted { (abs($1.correlation), $0.id) < (abs($0.correlation), $1.id) }.map(\.finding)
    }

    /// Links that stand on these days alone.
    private static func links(in days: PatternDays) -> [PatternComparison] {
        let tested = PatternHabit.allCases.flatMap { habit in
            habit.outcomes.compactMap { PatternComparison(habit: habit, outcome: $0, days: days) }
        }
        return unlikelyByChance(tested).filter(\.isNoticeable)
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
