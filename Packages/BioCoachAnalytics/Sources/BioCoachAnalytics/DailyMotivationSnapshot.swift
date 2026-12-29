public import BioCoachDomain
import Foundation

/// Deterministic daily motivation, 5-pillar scores, consistency streak, and metric evaluations.
public struct DailyMotivationSnapshot: Equatable, Sendable {
    public let scores: CoachPillarScores
    public let overallBand: MetricHealthBand
    public let weeklyWorkoutsCompleted: Int
    public let weeklyWorkoutsTarget: Int
    public let trainingStreakWeeks: Int
    public let isStreakProtected: Bool
    public let hydrationBottles: Double
    public let hydrationGoalBottles: Int
    public let motivationHeadline: String
    public let motivationDetail: String
    public let metrics: [HealthMetricInsight]

    public func metric(id: String) -> HealthMetricInsight? {
        metrics.first { $0.id == id }
    }

    public static func build(
        input: HistoricalAnalytics3DEngine.Input,
        goals: ProgressGoals
    ) -> Self {
        let targetWorkouts = goals.workoutDaysPerWeek ?? 4
        let sorted = input.healthSnapshots.sorted { $0.day < $1.day }
        let window7 = recentWindow(sorted, days: 7, through: input.referenceDate, calendar: input.calendar)
        let scoringEngine = PillarScoringEngine(targetWorkoutsPerWeek: targetWorkouts)
        let scores = scoringEngine.score(
            window: mergeWorkouts(input.workouts, into: window7, calendar: input.calendar)
        )
        let milestones = ProgressMilestones(input: input)
        let streak = milestones.tracks
            .first(where: { $0.id == "training" })?
            .streak(workoutDaysPerWeek: targetWorkouts)

        let todayID = DailyHealthSnapshot.dayIdentifier(for: input.referenceDate, calendar: input.calendar)
        let today = sorted.first { $0.id == todayID }
        let metrics = buildRecoveryMetrics(today: today, recent7: window7)
            + buildLifestyleMetrics(today: today, input: input)
        let copy = buildMotivationCopy(
            scores: scores,
            completed: milestones.trainingDaysThisWeek,
            target: targetWorkouts,
            streakWeeks: streak?.current ?? 0,
            metrics: metrics
        )
        return Self(
            scores: scores,
            overallBand: band(forScore: scores.overall),
            weeklyWorkoutsCompleted: milestones.trainingDaysThisWeek,
            weeklyWorkoutsTarget: targetWorkouts,
            trainingStreakWeeks: streak?.current ?? 0,
            isStreakProtected: streak?.isProtected ?? false,
            hydrationBottles: hydrationBottleCount(
                wellness: input.wellnessSnapshot,
                on: input.referenceDate,
                calendar: input.calendar
            ),
            hydrationGoalBottles: max(1, input.wellnessSnapshot.waterRoutine?.dailyBottleGoal ?? 2),
            motivationHeadline: copy.0,
            motivationDetail: copy.1,
            metrics: metrics
        )
    }

    static func band(forScore score: Int) -> MetricHealthBand {
        if score >= 75 {
            return .optimal
        }
        if score >= 50 {
            return .steady
        }
        return .needsFocus
    }

    private static func recentWindow(
        _ sorted: [DailyHealthSnapshot],
        days: Int,
        through referenceDate: Date,
        calendar: Calendar
    ) -> [DailyHealthSnapshot] {
        let end = calendar.startOfDay(for: referenceDate)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: end) else {
            return sorted
        }
        return sorted.filter {
            let day = calendar.startOfDay(for: $0.day)
            return day >= start && day <= end
        }
    }

    private static func mergeWorkouts(
        _ workouts: [WorkoutSession],
        into snapshots: [DailyHealthSnapshot],
        calendar: Calendar
    ) -> [DailyHealthSnapshot] {
        let grouped = Dictionary(grouping: workouts.filter { !$0.sets.isEmpty }) {
            DailyHealthSnapshot.dayIdentifier(for: $0.startedAt, calendar: calendar)
        }
        return snapshots.map { snap in
            let extra = grouped[snap.id] ?? []
            guard !extra.isEmpty, snap.workouts.isEmpty else { return snap }
            return DailyHealthSnapshot(
                id: snap.id,
                day: snap.day,
                steps: snap.steps,
                activeEnergyKcal: snap.activeEnergyKcal,
                sleep: snap.sleep,
                nutrition: snap.nutrition,
                mood: snap.mood,
                workouts: extra,
                importedActivities: snap.importedActivities,
                heart: snap.heart,
                hasMeasuredSteps: snap.hasMeasuredSteps,
                hasMeasuredActiveEnergy: snap.hasMeasuredActiveEnergy
            )
        }
    }

    private static func hydrationBottleCount(
        wellness: WellnessRoutineSnapshot,
        on date: Date,
        calendar: Calendar
    ) -> Double {
        let effectiveML = wellness.waterLogs
            .filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
            .reduce(0) { $0 + $1.effectiveHydrationMillilitres }
        let bottle = max(
            1,
            wellness.waterRoutine?.bottleAmountMillilitres ?? WaterRoutine.defaultBottleMillilitres
        )
        return Double(effectiveML) / Double(bottle)
    }

    private static func buildMotivationCopy(
        scores: CoachPillarScores,
        completed: Int,
        target: Int,
        streakWeeks: Int,
        metrics: [HealthMetricInsight]
    ) -> (String, String) {
        let remaining = max(0, target - completed)
        let headline: String = if completed >= target {
            streakWeeks >= 2
                ? "Weekly goal hit · \(streakWeeks)-week streak"
                : "Weekly training goal complete"
        } else if streakWeeks >= 2 {
            "\(streakWeeks)-week streak · \(remaining) session\(remaining == 1 ? "" : "s") left"
        } else {
            "\(completed) of \(target) workouts this week"
        }
        if let focus = metrics.first(where: { $0.band == .needsFocus }) {
            let dir = focus.directionality.shortLabel.lowercased()
            return (headline, "Focus today: \(focus.title) (\(dir)).")
        }
        if let win = metrics.first(where: {
            $0.band == .optimal && $0.isPositiveTrend == true && $0.id != "caffeine" && $0.deltaText != nil
        }) {
            let trendPhrase = win.directionality == .lowerIsBetter ? "improving" : "trending up"
            let delta = win.deltaText ?? "on track"
            return (headline, "\(win.title) \(trendPhrase) (\(delta)). Keep momentum.")
        }
        return (headline, "Overall score \(scores.overall)/100. Stay consistent today.")
    }
}
