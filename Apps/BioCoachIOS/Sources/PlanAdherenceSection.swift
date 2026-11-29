import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct PlanAdherenceSection: View {
    let plans: [PlannedActivityBlock]
    let workouts: [WorkoutSession]

    var body: some View {
        let summary = PlanAdherence.evaluate(
            plans: plans,
            workouts: workouts,
            through: Date(),
            calendar: .current
        )
        let total = summary.total
        Section("Plan follow-through") {
            if total.planned == 0 {
                Text("Completed strength plans will appear here.")
                    .foregroundStyle(.secondary)
            } else {
                Text(
                    "\(total.completed) of \(total.planned) elapsed strength plans matched a workout."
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
        }
    }
}
