import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct PlanAdherenceSection: View {
    let plans: [PlannedActivityBlock]
    let workouts: [WorkoutSession]
    var matches: [ActivityMatch] = []

    var body: some View {
        let summary = PlanAdherence.evaluate(
            plans: plans,
            workouts: workouts,
            matches: matches,
            through: Date(),
            calendar: .current
        )
        let total = summary.total
        Section("Plan follow-through") {
            if total.planned == 0, summary.movement.planned == 0 {
                Text("Completed plans will appear here.")
                    .foregroundStyle(.secondary)
            }
            if total.planned > 0 {
                Text(
                    "\(total.completed) of \(total.planned) elapsed plans have completion evidence."
                )
                if let pattern = summary.pattern {
                    LabeledContent(
                        "Before noon",
                        value: "\(pattern.beforeNoon.completed) of \(pattern.beforeNoon.planned)"
                    )
                    LabeledContent(
                        "Noon or later",
                        value: "\(pattern.afterNoon.completed) of \(pattern.afterNoon.planned)"
                    )
                }
            }
            if summary.movement.planned > 0 {
                LabeledContent(
                    "Planned walks",
                    value: "\(summary.movement.completed) of \(summary.movement.planned) matched"
                )
            }
        }
    }
}
