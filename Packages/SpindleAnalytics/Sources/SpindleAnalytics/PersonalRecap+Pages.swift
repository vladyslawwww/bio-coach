import Foundation
import SpindleDomain

extension PersonalRecap {
    static func buildCalendarPages(context: PeriodContext) -> [Page] {
        [
            movementPage(context: context),
            pillarsPage(context: context),
            bestLiftPage(context: context),
            trainingSummaryPage(context: context),
            bodyPage(context: context),
            patternPage(context: context),
        ].compactMap(\.self)
    }

    // MARK: - 1. Five pillars (reuses PillarCalendarEngine)

    private static func pillarsPage(context: PeriodContext) -> Page? {
        let days = PillarCalendarEngine.range(
            from: context.bounds.start,
            to: context.effectiveEnd,
            input: context.input,
            thresholds: context.thresholds
        ).filter { !$0.isFuture }
        let activeCount = days.count { day in
            day.pillars.contains { !$0.parts.isEmpty }
        }
        guard activeCount >= 2 else { return nil }
        let stats = pillarStats(in: days)
        guard
            stats.count >= 2,
            let best = stats.max(by: { $0.percent < $1.percent })
        else { return nil }
        let lowest = stats.min(by: { $0.percent < $1.percent })
        let bars = stats.map {
            Bar(
                id: "pillar-\($0.pillar.rawValue)",
                label: $0.pillar.title,
                valueText: "\($0.percent)%",
                fill: Double($0.percent) / 100.0,
                pillar: $0.pillar
            )
        }
        return Page(
            id: "pillars",
            eyebrow: "Your five pillars",
            headline: "\(best.pillar.title) led at \(best.percent)%.",
            detail: pillarsDetail(best: best, lowest: lowest),
            pillar: best.pillar,
            scene: scene(for: best.pillar),
            bars: bars,
            facts: stats.map { "\($0.pillar.title): \($0.met) of \($0.tracked) days (\($0.percent)%)" }
        )
    }

    private struct PillarStat {
        let pillar: PillarKind
        let percent: Int
        let met: Int
        let tracked: Int
    }

    /// Counts only days with recorded evidence (`!parts.isEmpty`), matching `PillarCalendarEngine.averages`.
    /// Real pauses clear `parts` and stay excluded; automatic rest days keep their `parts` and count
    /// honestly.
    private static func pillarStats(in days: [PillarCalendarDay]) -> [PillarStat] {
        PillarKind.allCases.compactMap { pillar -> PillarStat? in
            let tracked = days.compactMap { $0.detail(for: pillar) }.filter { !$0.parts.isEmpty }
            guard !tracked.isEmpty else { return nil }
            let met = tracked.count { $0.status == .met }
            let percent = Int((Double(met) / Double(tracked.count) * 100).rounded())
            return PillarStat(pillar: pillar, percent: percent, met: met, tracked: tracked.count)
        }
    }

    private static func pillarsDetail(best: PillarStat, lowest: PillarStat?) -> String {
        let lead = "\(best.pillar.title) met on \(best.met) of \(best.tracked) days."
        guard
            let lowest, lowest.pillar != best.pillar,
            best.percent - lowest.percent >= 10 else { return lead }
        return "\(lead) \(lowest.pillar.title) had the most room at \(lowest.percent)%."
    }

    // MARK: - 2. Movement: steps or recorded on-foot distance (kept separate)

    private static func movementPage(context: PeriodContext) -> Page? {
        distanceMovementPage(context: context) ?? stepsMovementPage(context: context)
    }

    private static func distanceMovementPage(context: PeriodContext) -> Page? {
        let current = periodDistanceKm(
            from: context.bounds.start,
            before: context.bounds.nextStart,
            input: context.input
        )
        guard current.km >= 5 else { return nil }
        let prior = priorDistanceComparison(context: context, current: current)
        let kmText = formatMetric(current.km)
        let detail = prior?.text
            ?? "Across \(current.days) recorded \(current.days == 1 ? "day" : "days")."
        return Page(
            id: "movement-distance",
            eyebrow: context.label,
            headline: "\(kmText) km on foot.",
            detail: detail,
            pillar: .movement,
            scene: .walk,
            bars: prior?.bars ?? [],
            facts: [
                "Distance on foot: \(kmText) km across \(current.days) "
                    + (current.days == 1 ? "day" : "days"),
            ] + (prior?.facts ?? [])
        )
    }

    private static func stepsMovementPage(context: PeriodContext) -> Page? {
        let current = periodSteps(
            from: context.bounds.start,
            before: context.bounds.nextStart,
            input: context.input
        )
        guard current.total >= 10000, current.days >= 2 else { return nil }
        let average = current.total / current.days
        let prior = priorStepsComparison(context: context, current: current)
        let detail = prior?.text
            ?? "Averaging \(average.formatted()) steps across \(current.days) days."
        return Page(
            id: "movement-steps",
            eyebrow: context.label,
            headline: "\(current.total.formatted()) steps.",
            detail: detail,
            pillar: .movement,
            scene: .walk,
            bars: prior?.bars ?? [],
            facts: [
                "Steps: \(current.total.formatted()) across \(current.days) days",
                "Daily average: \(average.formatted()) steps",
            ] + (prior?.facts ?? [])
        )
    }

    // MARK: - 3. Best strength lift / PR (reuses ExerciseProgressAnalytics + ProgressMilestones lift identity)

    private static func bestLiftPage(context: PeriodContext) -> Page? {
        let inPeriod = context.input.workouts.filter {
            context.contains($0.startedAt) && $0.sets.contains { !$0.isWarmup && $0.loadKg > 0 }
        }
        let prior = context.input.workouts.filter { $0.startedAt < context.bounds.start }
        let workingSets = inPeriod.flatMap { session in
            session.sets.filter { !$0.isWarmup && $0.loadKg > 0 && $0.loadKg.isFinite }
        }
        guard !workingSets.isEmpty else { return nil }
        if let pr = bestNewPR(in: workingSets, priorWorkouts: prior, input: context.input) {
            return liftPRPage(name: pr.name, load: pr.load, previous: pr.previous)
        }
        guard
            inPeriod.count >= 2,
            let heaviest = workingSets.max(by: { lhs, rhs in
                lhs.loadKg != rhs.loadKg ? lhs.loadKg < rhs.loadKg : lhs.exerciseName > rhs.exerciseName
            })
        else { return nil }
        let loadText = formatMetric(heaviest.loadKg)
        return Page(
            id: "best-lift",
            eyebrow: "Best moment",
            headline: "\(loadText) kg \(heaviest.exerciseName).",
            detail: "Your heaviest working set across \(inPeriod.count) sessions.",
            pillar: .strength,
            scene: .train,
            facts: ["Heaviest set: \(loadText) kg \(heaviest.exerciseName) across \(inPeriod.count) sessions"]
        )
    }

    private static func liftPRPage(name: String, load: Double, previous: Double) -> Page {
        let loadText = formatMetric(load)
        let prevText = formatMetric(previous)
        return Page(
            id: "best-lift-pr",
            eyebrow: "Best moment",
            headline: "\(loadText) kg \(name).",
            detail: "Up \(formatMetric(load - previous)) kg from your previous best of \(prevText) kg.",
            pillar: .strength,
            scene: .train,
            bars: [
                Bar(
                    id: "lift-prev",
                    label: "Before",
                    valueText: "\(prevText) kg",
                    fill: previous / load,
                    pillar: .strength,
                    isMuted: true
                ),
                Bar(
                    id: "lift-now",
                    label: "Now",
                    valueText: "\(loadText) kg",
                    fill: 1.0,
                    pillar: .strength
                ),
            ],
            facts: ["\(name) best: \(loadText) kg (previous best \(prevText) kg)"]
        )
    }

    private struct LiftBest {
        let name: String
        let load: Double
        let exerciseID: String?
    }

    private struct LiftPRCandidate {
        let name: String
        let load: Double
        let previous: Double
    }

    private static func bestNewPR(
        in workingSets: [ExerciseSetLog],
        priorWorkouts: [WorkoutSession],
        input: HistoricalAnalytics3DEngine.Input
    ) -> LiftPRCandidate? {
        let explicitIDs = ProgressMilestones.unambiguousExplicitIDs(in: input)
        var bestByKey: [String: LiftBest] = [:]
        for set in workingSets {
            let key = ProgressMilestones.canonicalLiftKey(for: set, explicitIDs: explicitIDs)
            guard !key.isEmpty else { continue }
            if set.loadKg > (bestByKey[key]?.load ?? 0) {
                bestByKey[key] = LiftBest(
                    name: set.exerciseName,
                    load: set.loadKg,
                    exerciseID: set.exerciseID
                )
            }
        }
        let prs = bestByKey.values.compactMap { entry -> LiftPRCandidate? in
            let priorPR = ExerciseProgressAnalytics.personalRecords(
                forExerciseName: entry.name,
                exerciseID: entry.exerciseID,
                in: priorWorkouts
            ).maxWeightKg
            guard let previous = priorPR, previous > 0, entry.load > previous else { return nil }
            return LiftPRCandidate(name: entry.name, load: entry.load, previous: previous)
        }
        return prs.max { lhs, rhs in
            let lhsGain = lhs.load - lhs.previous
            let rhsGain = rhs.load - rhs.previous
            if lhsGain != rhsGain {
                return lhsGain < rhsGain
            }
            if lhs.load != rhs.load {
                return lhs.load < rhs.load
            }
            return lhs.name > rhs.name
        }
    }

    // MARK: - 4. Training volume & short sessions

    private static func trainingSummaryPage(context: PeriodContext) -> Page? {
        let sessions = context.input.workouts.filter {
            context.contains($0.startedAt) && $0.sets.contains { !$0.isWarmup }
        }
        let minimum = context.kind == .week ? 2 : 3
        guard sessions.count >= minimum else { return nil }

        let timed = sessions.compactMap(\.measuredDurationMinutes)
        let shortCount = timed.count { $0 <= 25 }
        let hasShortBreakdown = timed.count >= 2 && shortCount >= 2
        let bars = hasShortBreakdown ? shortSessionBars(shortCount: shortCount, timedCount: timed.count) : []
        let detail = if hasShortBreakdown {
            timed.count == sessions.count
                ? "\(shortCount) of \(timed.count) took 25 minutes or less."
                : "\(shortCount) of \(timed.count) timed sessions took 25 minutes or less."
        } else {
            "Logged across \(sessions.count) sessions."
        }
        var facts = ["Completed sessions: \(sessions.count)"]
        if !timed.isEmpty {
            facts.append("Timed sessions 25 min or less: \(shortCount) of \(timed.count)")
        }
        return Page(
            id: "training-summary",
            eyebrow: context.label,
            headline: "\(sessions.count) workouts.",
            detail: detail,
            pillar: .strength,
            scene: .train,
            bars: bars,
            facts: facts
        )
    }

    private static func shortSessionBars(shortCount: Int, timedCount: Int) -> [Bar] {
        let longerCount = timedCount - shortCount
        return [
            Bar(
                id: "short-sessions",
                label: "25 min or less",
                valueText: "\(shortCount)",
                fill: Double(shortCount) / Double(timedCount),
                pillar: .strength
            ),
            Bar(
                id: "longer-sessions",
                label: "Over 25 min",
                valueText: "\(longerCount)",
                fill: Double(longerCount) / Double(timedCount),
                pillar: .strength,
                isMuted: true
            ),
        ]
    }
}
