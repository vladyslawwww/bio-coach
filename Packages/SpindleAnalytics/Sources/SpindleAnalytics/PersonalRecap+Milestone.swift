import Foundation
import SpindleDomain

extension PersonalRecap {
    /// Builds a recap celebrating the most notable earned milestone, reusing `ProgressMilestones`.
    /// Returns `nil` when no milestones have been earned yet.
    static func milestoneRecap(
        input: HistoricalAnalytics3DEngine.Input,
        bodyGoal: BodyGoal?
    ) -> PersonalRecap? {
        let milestones = ProgressMilestones(input: input, bodyGoal: bodyGoal)
        guard let featured = pickFeaturedEarned(from: milestones.earned) else { return nil }
        let start = earliestActivityDate(input: input) ?? input.referenceDate
        let pages = [
            headlinePage(
                featured: featured,
                allEarned: milestones.earned,
                startedAt: start,
                input: input
            ),
            thenAndNowLiftPage(input: input),
            shortSessionsMilestonePage(input: input),
            whatIsNextPage(milestones: milestones, input: input),
        ].compactMap(\.self)
        guard !pages.isEmpty else { return nil }
        return PersonalRecap(
            id: "milestone-\(featured.id)",
            kind: .milestone,
            title: Kind.milestone.shortTitle,
            periodLabel: featured.title,
            startDate: start,
            endDate: input.referenceDate,
            pages: pages
        )
    }

    private static func pickFeaturedEarned(from earned: [ProgressMilestones.Earned]) -> ProgressMilestones
        .Earned?
    {
        func best(of kind: ProgressMilestones.Kind) -> ProgressMilestones.Earned? {
            earned.filter { $0.kind == kind }.max { lhs, rhs in
                lhs.value != rhs.value ? lhs.value < rhs.value : lhs.id > rhs.id
            }
        }
        return best(of: .bodyGoal)
            ?? best(of: .workouts)
            ?? best(of: .distanceOnFoot)
            ?? best(of: .steps)
            ?? best(of: .lift)
    }

    private static func headlinePage(
        featured: ProgressMilestones.Earned,
        allEarned: [ProgressMilestones.Earned],
        startedAt: Date,
        input: HistoricalAnalytics3DEngine.Input
    ) -> Page {
        let cal = input.calendar
        let style = Date.FormatStyle(calendar: cal, timeZone: cal.timeZone).day().month(.wide)
        let prefix = cal.isDate(startedAt, inSameDayAs: input.referenceDate)
            ? "Reached today."
            : "Started on \(startedAt.formatted(style))."
        let extraCount = max(0, allEarned.count - 1)
        let suffix = extraCount > 0
            ? " Plus \(extraCount) other earned \(extraCount == 1 ? "milestone" : "milestones")."
            : " Earned milestones stay, even after a break."
        return Page(
            id: "milestone-headline",
            eyebrow: "Milestone",
            headline: "\(featured.title).",
            detail: prefix + suffix,
            pillar: featured.pillar,
            scene: scene(for: featured.pillar),
            facts: ["Earned milestones: \(allEarned.map(\.title).joined(separator: ", "))"]
        )
    }

    private struct LiftGain {
        let name: String
        let firstBest: Double
        let laterBest: Double
    }

    /// Compares first-day working best against best on any later day using canonical lift identity.
    private static func thenAndNowLiftPage(input: HistoricalAnalytics3DEngine.Input) -> Page? {
        guard let top = bestLiftGain(in: input) else { return nil }
        let firstText = "\(formatMetric(top.firstBest)) kg"
        let bestText = "\(formatMetric(top.laterBest)) kg"
        return Page(
            id: "milestone-then-and-now",
            eyebrow: "Then and now",
            headline: "Your first \(top.name) was \(firstText).",
            detail: "Now your best is \(bestText).",
            pillar: .strength,
            scene: .walk,
            bars: [
                Bar(
                    id: "then",
                    label: "First",
                    valueText: firstText,
                    fill: top.firstBest / top.laterBest,
                    pillar: .strength,
                    isMuted: true
                ),
                Bar(
                    id: "now",
                    label: "Best",
                    valueText: bestText,
                    fill: 1.0,
                    pillar: .strength
                ),
            ],
            facts: ["\(top.name) progressed from \(firstText) to \(bestText)"]
        )
    }

    private static func bestLiftGain(in input: HistoricalAnalytics3DEngine.Input) -> LiftGain? {
        let candidates = ProgressMilestones.canonicalLiftHistories(in: input)
            .compactMap { history -> LiftGain? in
                let sorted = history.dailyBest.sorted { $0.key < $1.key }
                guard
                    let first = sorted.first, let laterBest = sorted.dropFirst().map(\.value).max(),
                    laterBest > first.value
                else {
                    return nil
                }
                return LiftGain(name: history.displayName, firstBest: first.value, laterBest: laterBest)
            }
        return candidates.max { lhs, rhs in
            let lhsGain = lhs.laterBest - lhs.firstBest
            let rhsGain = rhs.laterBest - rhs.firstBest
            if lhsGain != rhsGain {
                return lhsGain < rhsGain
            }
            if lhs.laterBest != rhs.laterBest {
                return lhs.laterBest < rhs.laterBest
            }
            // mutant-equivalent: tied gain, best, and name produce identical page content
            return lhs.name > rhs.name
        }
    }

    /// Included only when a majority of sessions with measured durations took 25 minutes or less.
    private static func shortSessionsMilestonePage(input: HistoricalAnalytics3DEngine.Input) -> Page? {
        let sessions = input.workouts.filter {
            $0.startedAt <= input.referenceDate && $0.sets.contains { !$0.isWarmup }
        }
        let timed = sessions.compactMap(\.measuredDurationMinutes)
        let shortCount = timed.count { $0 <= 25 }
        guard timed.count >= 5, shortCount * 2 > timed.count else { return nil }
        let longerCount = timed.count - shortCount
        let detail = timed.count == sessions.count
            ? "\(shortCount) of \(timed.count) sessions took 25 minutes or less."
            : "\(shortCount) of \(timed.count) timed sessions took 25 minutes or less."
        return Page(
            id: "milestone-short-sessions",
            eyebrow: "What got you here",
            headline: "Short sessions carried you.",
            detail: detail,
            pillar: .strength,
            scene: .checkIn,
            bars: [
                Bar(
                    id: "ms-short",
                    label: "25 min or less",
                    valueText: "\(shortCount)",
                    fill: Double(shortCount) / Double(timed.count),
                    pillar: .strength
                ),
                Bar(
                    id: "ms-long",
                    label: "Over 25 min",
                    valueText: "\(longerCount)",
                    fill: Double(longerCount) / Double(timed.count),
                    pillar: .strength,
                    isMuted: true
                ),
            ],
            facts: ["Timed sessions 25 min or less: \(shortCount) of \(timed.count)"]
        )
    }

    private static func whatIsNextPage(
        milestones: ProgressMilestones,
        input: HistoricalAnalytics3DEngine.Input
    ) -> Page? {
        guard let next = milestones.next else { return nil }
        let cal = input.calendar
        let style = Date.FormatStyle(calendar: cal, timeZone: cal.timeZone).day().month(.wide)
        let detail = if let dates = next.expectedDates {
            "\(next.remainingText). At your pace, between "
                + "\(dates.lowerBound.formatted(style)) and \(dates.upperBound.formatted(style))."
        } else {
            "\(next.remainingText). Keep going and a date range appears once your pace settles."
        }
        return Page(
            id: "milestone-next",
            eyebrow: "What is next",
            headline: "Next: \(next.title).",
            detail: detail,
            pillar: next.pillar,
            scene: .covered,
            facts: ["Next milestone: \(next.title) (\(next.remainingText))"]
        )
    }

    private static func earliestActivityDate(input: HistoricalAnalytics3DEngine.Input) -> Date? {
        let workoutMin = input.workouts
            .filter { $0.startedAt <= input.referenceDate && $0.sets.contains { !$0.isWarmup } }
            .map(\.startedAt)
            .min()
        let stepMin = input.healthSnapshots
            .filter { $0.day <= input.referenceDate && ($0.measuredSteps ?? 0) > 0 }
            .map(\.day)
            .min()
        let walkMin = input.cardio
            .filter {
                $0.startedAt <= input.referenceDate // mutant-equivalent: nil fallback is input.referenceDate
                    && ProgressMilestones.isOnFoot(activity: $0.activity)
                    && ($0.distanceMeters ?? 0) > 0
            }
            .map(\.startedAt)
            .min()
        return [workoutMin, stepMin, walkMin].compactMap(\.self).min()
    }
}
