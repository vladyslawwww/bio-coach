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
            headlinePage(featured: featured, startedAt: start, input: input),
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
        if let body = earned.first(where: { $0.kind == .bodyGoal }) {
            return body
        }
        if let workout = earned.filter({ $0.kind == .workouts }).max(by: { $0.value < $1.value }) {
            return workout
        }
        if let distance = earned.filter({ $0.kind == .distanceOnFoot }).max(by: { $0.value < $1.value }) {
            return distance
        }
        if let steps = earned.filter({ $0.kind == .steps }).max(by: { $0.value < $1.value }) {
            return steps
        }
        return earned.max(by: { $0.value < $1.value })
    }

    private static func headlinePage(
        featured: ProgressMilestones.Earned,
        startedAt: Date,
        input: HistoricalAnalytics3DEngine.Input
    ) -> Page {
        let cal = input.calendar
        let style = Date.FormatStyle(calendar: cal, timeZone: cal.timeZone).day().month(.wide)
        let detail = cal.isDate(startedAt, inSameDayAs: input.referenceDate)
            ? "Reached today. Earned milestones stay, even after a break."
            : "Started on \(startedAt.formatted(style)). Earned milestones stay, even after a break."
        return Page(
            id: "milestone-headline",
            eyebrow: "Milestone",
            headline: "\(featured.title).",
            detail: detail,
            pillar: featured.pillar,
            scene: scene(for: featured.pillar),
            facts: ["Earned milestone: \(featured.title)"]
        )
    }

    private struct LiftProgression {
        let name: String
        let first: Double
        var best: Double
        var days: Set<Date>
    }

    private static func thenAndNowLiftPage(input: HistoricalAnalytics3DEngine.Input) -> Page? {
        let improved = liftProgressions(in: input).filter { $0.days.count >= 2 && $0.best > $0.first }
        guard let top = improved.max(by: { ($0.best - $0.first) < ($1.best - $1.first) }) else { return nil }
        let firstText = "\(formatMetric(top.first)) kg"
        let bestText = "\(formatMetric(top.best)) kg"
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
                    fill: top.first / top.best,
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

    private static func liftProgressions(in input: HistoricalAnalytics3DEngine.Input) -> [LiftProgression] {
        let cal = input.calendar
        let validWorkouts = input.workouts
            .filter { $0.startedAt <= input.referenceDate }
            .sorted(by: WorkoutSession.chronologicalOrder)
        var byExercise: [String: LiftProgression] = [:]
        for session in validWorkouts {
            let day = cal.startOfDay(for: session.startedAt)
            for set in session.sets where !set.isWarmup && set.loadKg > 0 && set.loadKg.isFinite {
                let key = (set.exerciseID ?? set.exerciseName).lowercased()
                if var entry = byExercise[key] {
                    entry.best = max(entry.best, set.loadKg)
                    entry.days.insert(day)
                    byExercise[key] = entry
                } else {
                    byExercise[key] = LiftProgression(
                        name: set.exerciseName,
                        first: set.loadKg,
                        best: set.loadKg,
                        days: [day]
                    )
                }
            }
        }
        return Array(byExercise.values)
    }

    private static func shortSessionsMilestonePage(input: HistoricalAnalytics3DEngine.Input) -> Page? {
        let cal = input.calendar
        let sessions = input.workouts.filter {
            $0.startedAt <= input.referenceDate && $0.sets.contains { !$0.isWarmup }
        }
        let uniqueDays = Set(sessions.map { cal.startOfDay(for: $0.startedAt) })
        let shortDays = Set(
            sessions.filter { $0.isMinimumViableSession || $0.durationMinutes <= 25 }
                .map { cal.startOfDay(for: $0.startedAt) }
        ).count
        guard uniqueDays.count >= 5, shortDays >= 2 else { return nil }
        let longerDays = uniqueDays.count - shortDays
        return Page(
            id: "milestone-short-sessions",
            eyebrow: "What got you here",
            headline: "Short sessions carried you.",
            detail: "\(shortDays) of \(uniqueDays.count) sessions took 25 minutes or less.",
            pillar: .strength,
            scene: .checkIn,
            bars: [
                Bar(
                    id: "ms-short",
                    label: "Under 25 min",
                    valueText: "\(shortDays)",
                    fill: Double(shortDays) / Double(uniqueDays.count),
                    pillar: .strength
                ),
                Bar(
                    id: "ms-long",
                    label: "Longer",
                    valueText: "\(longerDays)",
                    fill: Double(longerDays) / Double(uniqueDays.count),
                    pillar: .strength,
                    isMuted: true
                ),
            ],
            facts: ["Short sessions: \(shortDays) of \(uniqueDays.count) total workout days"]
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
                $0.startedAt <= input.referenceDate
                    && ProgressMilestones.isOnFoot(activity: $0.activity)
                    && ($0.distanceMeters ?? 0) > 0
            }
            .map(\.startedAt)
            .min()
        return [workoutMin, stepMin, walkMin].compactMap(\.self).min()
    }
}
