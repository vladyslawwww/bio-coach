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
            day.pillars.contains { $0.status == .met || $0.status == .partial }
        }
        guard activeCount >= 2 else { return nil }
        let stats = pillarStats(in: days)
        guard stats.count >= 2, let best = stats.max(by: { $0.percent < $1.percent }) else { return nil }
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

    private static func pillarStats(in days: [PillarCalendarDay]) -> [PillarStat] {
        PillarKind.allCases.compactMap { pillar -> PillarStat? in
            let tracked = days.compactMap { $0.detail(for: pillar) }.filter { $0.status != .protected }
            let hasEvidence = tracked
                .contains { $0.progress > 0 || $0.status == .met || $0.status == .partial }
            guard hasEvidence, !tracked.isEmpty else { return nil }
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
            from: context.bounds.start, through: context.effectiveEnd, input: context.input
        )
        guard current.km >= 5 else { return nil }
        let prior = priorDistanceComparison(context: context, currentKm: current.km)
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
            facts: ["Distance on foot: \(kmText) km across \(current.days) days"] + (prior?.facts ?? [])
        )
    }

    private static func stepsMovementPage(context: PeriodContext) -> Page? {
        let current = periodSteps(
            from: context.bounds.start, through: context.effectiveEnd, input: context.input
        )
        guard current.total >= 10000, current.days >= 2 else { return nil }
        let average = current.total / current.days
        let prior = priorStepsComparison(context: context, currentTotal: current.total)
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

    // MARK: - 3. Best strength lift / PR (reuses ExerciseProgressAnalytics)

    private static func bestLiftPage(context: PeriodContext) -> Page? {
        let inPeriod = context.input.workouts.filter {
            context.contains($0.startedAt) && $0.sets.contains { !$0.isWarmup && $0.loadKg > 0 }
        }
        let prior = context.input.workouts.filter { $0.startedAt < context.bounds.start }
        let workingSets = inPeriod.flatMap { session in
            session.sets.filter { !$0.isWarmup && $0.loadKg > 0 && $0.loadKg.isFinite }
        }
        guard !workingSets.isEmpty else { return nil }
        if let pr = bestNewPR(in: workingSets, priorWorkouts: prior) {
            return liftPRPage(name: pr.name, load: pr.load, previous: pr.previous)
        }
        guard inPeriod.count >= 2, let heaviest = workingSets.max(by: { $0.loadKg < $1.loadKg })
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
        priorWorkouts: [WorkoutSession]
    ) -> LiftPRCandidate? {
        var bestByName: [String: LiftBest] = [:]
        for set in workingSets {
            let key = (set.exerciseID ?? set.exerciseName).lowercased()
            if set.loadKg > (bestByName[key]?.load ?? 0) {
                bestByName[key] = LiftBest(
                    name: set.exerciseName,
                    load: set.loadKg,
                    exerciseID: set.exerciseID
                )
            }
        }
        let prs = bestByName.values.compactMap { entry -> LiftPRCandidate? in
            let priorPR = ExerciseProgressAnalytics.personalRecords(
                forExerciseName: entry.name,
                exerciseID: entry.exerciseID,
                in: priorWorkouts
            ).maxWeightKg
            guard let previous = priorPR, entry.load > previous else { return nil }
            return LiftPRCandidate(name: entry.name, load: entry.load, previous: previous)
        }
        return prs.max { ($0.load - $0.previous) < ($1.load - $1.previous) }
    }

    // MARK: - 4. Training volume & short sessions

    private static func trainingSummaryPage(context: PeriodContext) -> Page? {
        let cal = context.input.calendar
        let sessions = context.input.workouts.filter {
            context.contains($0.startedAt) && $0.sets.contains { !$0.isWarmup }
        }
        let uniqueDays = Set(sessions.map { cal.startOfDay(for: $0.startedAt) })
        let minimum = context.kind == .week ? 2 : 3
        guard uniqueDays.count >= minimum else { return nil }

        let shortDays = Set(
            sessions.filter { $0.isMinimumViableSession || $0.durationMinutes <= 25 }
                .map { cal.startOfDay(for: $0.startedAt) }
        ).count
        let longerDays = uniqueDays.count - shortDays
        let bars: [Bar] = shortDays >= 2 ? [
            Bar(
                id: "short-sessions",
                label: "Under 25 min",
                valueText: "\(shortDays)",
                fill: Double(shortDays) / Double(uniqueDays.count),
                pillar: .strength
            ),
            Bar(
                id: "longer-sessions",
                label: "Longer",
                valueText: "\(longerDays)",
                fill: Double(longerDays) / Double(uniqueDays.count),
                pillar: .strength,
                isMuted: true
            ),
        ] : []
        let detail = shortDays >= 2
            ? "\(shortDays) of \(uniqueDays.count) took 25 minutes or less."
            : "Logged across \(uniqueDays.count) training days."
        return Page(
            id: "training-summary",
            eyebrow: context.label,
            headline: "\(uniqueDays.count) workouts.",
            detail: detail,
            pillar: .strength,
            scene: .train,
            bars: bars,
            facts: ["Completed training days: \(uniqueDays.count)", "Short sessions: \(shortDays)"]
        )
    }
}
