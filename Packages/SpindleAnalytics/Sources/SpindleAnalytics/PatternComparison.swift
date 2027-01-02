import Foundation
import SpindleDomain

/// One habit compared with one outcome over the days that have both.
struct PatternComparison {
    let correlation: Double
    /// How often chance alone would give a link this strong.
    let chance: Double
    private let habit: PatternHabit
    private let outcome: PatternOutcome
    private let split: Double
    private let more: [Double]
    private let less: [Double]

    var id: String {
        "\(habit.rawValue)-\(outcome.rawValue)"
    }

    /// Nil without enough days, or without enough days on both sides.
    init?(habit: PatternHabit, outcome: PatternOutcome, days: PatternDays) {
        let causes = days.habits[habit] ?? [:]
        let results = days.outcomes[outcome] ?? [:]
        let shared = causes.keys.filter { results[$0] != nil }.sorted()
        guard shared.count >= PatternFinder.minimumDays else { return nil }
        let habitValues = shared.compactMap { causes[$0] }
        let outcomeValues = shared.compactMap { results[$0] }
        // What never changes cannot follow anything.
        // mutant-equivalent: Constant outcomes also fail standardization. This avoids ranking them.
        guard outcomeValues.contains(where: { $0 != outcomeValues[0] }) else { return nil }
        let split = habit.isYesOrNo ? 0.5 : PatternStatistics.evenSplit(habitValues)
        let pairs = zip(habitValues, outcomeValues)
        let more = pairs.filter { $0.0 > split }.map(\.1)
        let less = pairs.filter { $0.0 <= split }.map(\.1)
        guard
            min(more.count, less.count) >= PatternFinder.minimumGroup,
            let link = PatternStatistics.link(
                habitValues, outcomeValues, days: shared, isWeekend: shared.map(days.isWeekend)
            )
        else { return nil }
        self.habit = habit
        self.outcome = outcome
        self.split = split
        self.more = more
        self.less = less
        correlation = link.correlation
        chance = link.chance
    }

    /// Large enough to matter, and the plain averages agree with the statistics.
    var isNoticeable: Bool {
        abs(correlation) >= PatternFinder.minimumCorrelation
            && abs(difference) >= outcome.noticeableDifference
            // mutant-equivalent: Both magnitude checks already exclude zero.
            && (difference > 0) == (correlation > 0)
    }

    var finding: CorrelationFinding {
        CorrelationFinding(
            id: id,
            title: "\(habit.title) and \(outcome.title)",
            detail: "\(outcome.sentence) \(outcome.format(mean(more))) after \(habit.more(split)), "
                + "and \(outcome.format(mean(less))) after \(habit.less()).",
            daysCompared: more.count + less.count,
            difference: difference
        )
    }

    private var difference: Double {
        mean(more) - mean(less)
    }

    private func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(max(values.count, 1))
    }
}
