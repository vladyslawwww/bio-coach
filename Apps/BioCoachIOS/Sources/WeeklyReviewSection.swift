import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

struct WeeklyReviewSection: View {
    let snapshots: [DailyHealthSnapshot]
    let plans: [PlannedActivityBlock]
    let planChanges: [ActivityPlanChange]
    var matches: [ActivityMatch] = []
    let starterWeek: StarterWeek?
    var externalIsAmended = false
    var observesSnapshots = true
    let openPlan: () -> Void

    @State var baselineSnapshots: [DailyHealthSnapshot]?
    @State var previousRecommendation = ""
    @State var releaseProofUpdatedReviewID = ""
    @AppStorage("biocoach.weeklyReview.updatedID") var updatedReviewID = ""

    let calendar = Calendar.current
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Weekly review").font(.headline)
            if isAmended || externalIsAmended {
                Text("Updated after late Fitatu evidence.")
                    .font(.footnote.bold())
            }
            if let week, let scores {
                Text("\(week.start.formatted(date: .abbreviated, time: .omitted)) – "
                    + "\((weekEndLabel ?? week.end).formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(commitmentSummary)
                WeeklyReviewCustomCommitmentRow(
                    plans: thisWeekPlans,
                    matches: matches,
                    through: week.end,
                    calendar: calendar
                )
                Text("Missing evidence").font(.subheadline.bold())
                ForEach(missingEvidence, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
                Text("Five pillars").font(.subheadline.bold())
                WeeklyReviewPillarRow(
                    name: "Physique",
                    value: scores.physique,
                    previous: previousScores?.physique,
                    reason: "protein met target on \(evidence.proteinTargetDays) days; \(loggedSets) sets"
                )
                WeeklyReviewPillarRow(
                    name: "Longevity",
                    value: scores.longevity,
                    previous: previousScores?.longevity,
                    reason: "step goal on \(evidence.stepGoalDays) days; "
                        + "sleep recorded on \(evidence.sleepDays)"
                )
                WeeklyReviewPillarRow(
                    name: "Strength",
                    value: scores.strength,
                    previous: previousScores?.strength,
                    reason: "\(evidence.hardSets) hard sets of \(loggedSets)"
                )
                WeeklyReviewPillarRow(
                    name: "Consistency",
                    value: scores.consistency,
                    previous: previousScores?.consistency,
                    reason: "\(workouts.count) workouts; \(evidence.activeDays) active days"
                )
                WeeklyReviewPillarRow(
                    name: "Readiness & Mind",
                    value: scores.readiness,
                    previous: previousScores?.readiness,
                    reason: "\(evidence.checkInDays) check-ins; \(evidence.sleepDays) sleep records"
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
                WeeklyReviewCustomCommitmentRow(
                    plans: thisWeekPlans,
                    matches: matches,
                    through: week?.end ?? Date(),
                    calendar: calendar
                )
                Button("Prepare next week", action: openPlan)
                    .accessibilityIdentifier(AccessibilityID.weeklyReviewOpenPlan)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .bioCardChrome()
        .accessibilityIdentifier(AccessibilityID.weeklyReview)
        .onAppear {
            guard observesSnapshots else { return }
            baselineSnapshots = snapshots
            previousRecommendation = action
        }
        .onChange(of: snapshots) { _, updated in
            guard observesSnapshots else { return }
            handleUpdatedReviewSnapshots(updated)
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
