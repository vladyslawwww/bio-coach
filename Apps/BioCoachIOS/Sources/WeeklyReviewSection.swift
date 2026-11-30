import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

struct WeeklyReviewSection: View {
    let snapshots: [DailyHealthSnapshot]
    let plans: [PlannedActivityBlock]
    let planChanges: [ActivityPlanChange]
    let starterWeek: StarterWeek?
    let openPlan: () -> Void

    @State private var baselineSnapshots: [DailyHealthSnapshot]?
    @State private var previousRecommendation = ""
    @AppStorage("biocoach.weeklyReview.updatedID") private var updatedReviewID = ""

    private let calendar = Calendar.current
    private var referenceDay: Date {
        snapshots.map(\.day).max() ?? Date()
    }

    private var week: DateInterval? {
        calendar.dateInterval(of: .weekOfYear, for: referenceDay)
    }

    private var weekEndLabel: Date? {
        guard let week else { return nil }
        return calendar.date(byAdding: .second, value: -1, to: week.end)
    }

    private var reviewID: String {
        String(Int(week?.start.timeIntervalSince1970 ?? 0))
    }

    private var isAmended: Bool {
        updatedReviewID == reviewID
    }

    private var weekSnapshots: [DailyHealthSnapshot] {
        guard let week else { return [] }
        return snapshots.filter { week.contains($0.day) }
    }

    private var previousSnapshots: [DailyHealthSnapshot] {
        guard let week, let previousStart = calendar.date(byAdding: .day, value: -7, to: week.start) else {
            return []
        }
        return snapshots.filter { $0.day >= previousStart && $0.day < week.start }
    }

    private var thisWeekPlans: [PlannedActivityBlock] {
        guard let week else { return [] }
        return PlanAdherence.plansInForce(
            currentPlans: plans,
            changes: planChanges,
            through: weekEndLabel ?? week.end
        ).filter { week.contains($0.startDate) }
    }

    private var previousWeekPlans: [PlannedActivityBlock] {
        guard
            let week,
            let previousStart = calendar.date(byAdding: .day, value: -7, to: week.start),
            let cutoff = calendar.date(byAdding: .second, value: -1, to: week.start)
        else { return [] }
        let previousWeek = DateInterval(start: previousStart, end: week.start)
        return PlanAdherence.plansInForce(
            currentPlans: plans,
            changes: planChanges,
            through: cutoff
        ).filter { previousWeek.contains($0.startDate) }
    }

    private var scores: CoachPillarScores? {
        guard weekSnapshots.isEmpty == false else { return nil }
        return scoringEngine.score(window: weekSnapshots)
    }

    private var previousScores: CoachPillarScores? {
        guard previousSnapshots.isEmpty == false else { return nil }
        let target = max(
            previousWeekPlans.filter { $0.activityKind == .gym || $0.activityKind == .minimumViableSession }
                .count,
            1
        )
        return PillarScoringEngine(targetWorkoutsPerWeek: target).score(window: previousSnapshots)
    }

    private var action: String {
        OfflineDailyCoach().brief(scores: scores).oneNextAction
    }

    private var workouts: [WorkoutSession] {
        weekSnapshots.flatMap(\.workouts)
    }

    private var loggedSets: Int {
        workouts.reduce(0) { $0 + $1.sets.count }
    }

    private var proteinTargetDays: Int {
        weekSnapshots.filter { snapshot in
            guard let nutrition = snapshot.nutrition else { return false }
            return nutrition.proteinGrams >= nutrition.targetProteinGrams
        }.count
    }

    private var stepGoalDays: Int {
        weekSnapshots.filter { $0.steps >= scoringEngine.dailyStepGoal }.count
    }

    private var hardSets: Int {
        weekSnapshots.flatMap(\.workouts).flatMap(\.sets).filter { $0.rir <= 3 }.count
    }

    private var activeDays: Int {
        weekSnapshots.filter { $0.steps >= scoringEngine.dailyStepGoal / 2 }.count
    }

    private var checkInDays: Int {
        weekSnapshots.filter { $0.mood != nil }.count
    }

    private var sleepDays: Int {
        weekSnapshots.filter { $0.sleep != nil }.count
    }

    private var targetWorkoutsPerWeek: Int {
        max(
            thisWeekPlans.filter { $0.activityKind == .gym || $0.activityKind == .minimumViableSession }
                .count,
            1
        )
    }

    private var scoringEngine: PillarScoringEngine {
        PillarScoringEngine(targetWorkoutsPerWeek: targetWorkoutsPerWeek)
    }

    private var commitmentSummary: String {
        "Commitments: \(thisWeekPlans.count) planned activities; "
            + "\(adherence.total.completed) of \(adherence.total.planned) strength sessions completed; "
            + "\(workouts.count) workouts and \(loggedSets) sets recorded."
    }

    private var missingEvidence: [String] {
        let nutritionDays = weekSnapshots.filter { $0.nutrition != nil }.count
        let sleepDays = weekSnapshots.filter { $0.sleep != nil }.count
        let moodDays = weekSnapshots.filter { $0.mood != nil }.count
        return [
            "Nutrition: \(max(0, 7 - nutritionDays)) days missing",
            "Sleep: \(max(0, 7 - sleepDays)) days missing",
            "Check-ins: \(max(0, 7 - moodDays)) days missing",
            "Steps: \(7 - weekSnapshots.filter(\.hasMeasuredSteps).count) days unmeasured",
        ]
    }

    private var nextWeekPlans: [PlannedActivityBlock] {
        guard let week, let nextEnd = calendar.date(byAdding: .day, value: 7, to: week.end)
        else { return [] }
        return plans.filter { $0.startDate >= week.end && $0.startDate < nextEnd }
    }

    private var adherence: PlanAdherence {
        let matches = PlannedActivityMatcher().resolve(
            plans: thisWeekPlans,
            activities: weekSnapshots.flatMap(\.importedActivities)
        )
        return PlanAdherence.evaluate(
            plans: thisWeekPlans,
            workouts: workouts,
            matches: matches,
            through: week?.end ?? Date(),
            calendar: calendar
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Weekly review").font(.headline)
            if isAmended {
                Text("Updated after late Fitatu evidence.")
                    .font(.footnote.bold())
            }
            if let week, let scores {
                Text("\(week.start.formatted(date: .abbreviated, time: .omitted)) – "
                    + "\((weekEndLabel ?? week.end).formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(commitmentSummary)
                Text("Missing evidence").font(.subheadline.bold())
                ForEach(missingEvidence, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
                Text("Five pillars").font(.subheadline.bold())
                WeeklyReviewPillarRow(
                    name: "Physique",
                    value: scores.physique,
                    previous: previousScores?.physique,
                    reason: "protein met target on \(proteinTargetDays) days; \(loggedSets) sets"
                )
                WeeklyReviewPillarRow(
                    name: "Longevity",
                    value: scores.longevity,
                    previous: previousScores?.longevity,
                    reason: "step goal on \(stepGoalDays) days; sleep recorded on \(sleepDays)"
                )
                WeeklyReviewPillarRow(
                    name: "Strength",
                    value: scores.strength,
                    previous: previousScores?.strength,
                    reason: "\(hardSets) hard sets of \(loggedSets)"
                )
                WeeklyReviewPillarRow(
                    name: "Consistency",
                    value: scores.consistency,
                    previous: previousScores?.consistency,
                    reason: "\(workouts.count) workouts; \(activeDays) active days"
                )
                WeeklyReviewPillarRow(
                    name: "Readiness & Mind",
                    value: scores.readiness,
                    previous: previousScores?.readiness,
                    reason: "\(checkInDays) check-ins; \(sleepDays) sleep records"
                )
                Text("Next action: \(action)").font(.subheadline)
                if nextWeekPlans.isEmpty == false {
                    Text("Next week ready: \(nextWeekPlans.count) saved activities.")
                } else if let starterWeek {
                    Text("Next week ready: \(starterWeek.sessions.count) saved starter sessions.")
                } else {
                    Text("Next week is not planned yet.")
                }
                Button("Review plan", action: openPlan)
                    .accessibilityIdentifier(AccessibilityID.weeklyReviewOpenPlan)
            } else {
                Text("A weekly review will appear when this week's health or training evidence is available.")
                    .foregroundStyle(.secondary)
                Button("Prepare next week", action: openPlan)
                    .accessibilityIdentifier(AccessibilityID.weeklyReviewOpenPlan)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityIdentifier(AccessibilityID.weeklyReview)
        .onAppear {
            baselineSnapshots = snapshots
            previousRecommendation = action
        }
        .onChange(of: snapshots) { _, updatedSnapshots in
            guard
                let baselineSnapshots,
                baselineSnapshots.isEmpty == false,
                updatedSnapshots.contains(where: { updated in
                    guard
                        updated.nutrition?.source == .fitatuImport,
                        updated.day < calendar.startOfDay(for: Date()),
                        week?.contains(updated.day) == true
                    else { return false }
                    return baselineSnapshots.first(where: { $0.id == updated.id })?.nutrition != updated
                        .nutrition
                })
            else {
                previousRecommendation = action
                baselineSnapshots = updatedSnapshots
                return
            }
            let recommendation = action
            if isAmended == false {
                updatedReviewID = reviewID
            }
            Task { @MainActor in
                _ = await RecoveryReminderNotificationController.shared.scheduleWeeklyReviewAmendment(
                    reviewID: reviewID,
                    previousRecommendation: previousRecommendation,
                    updatedRecommendation: recommendation
                )
            }
            previousRecommendation = recommendation
            self.baselineSnapshots = updatedSnapshots
        }
    }
}

private struct WeeklyReviewPillarRow: View {
    let name: String
    let value: Int
    let previous: Int?
    let reason: String

    var body: some View {
        let change = previous.map { value - $0 }
        let trend = change.map { $0 == 0 ? "no change" : "\($0 > 0 ? "+" : "")\($0)" } ?? "baseline"
        Text("\(name): \(value) · \(trend) — \(reason)")
            .font(.footnote)
            .accessibilityLabel("\(name), \(value), \(trend), based on \(reason)")
    }
}
