import BioCoachAnalytics
import BioCoachDomain
import Charts
import SwiftUI

struct WeightReviewSection: View {
    let report: BodyWeightReview
    let goals: ProgressGoalStore
    @State private var monthly = false
    @State private var weightTarget = ""

    var body: some View {
        Section("Weight Review") {
            Picker("Period", selection: $monthly) {
                Text("Weekly").tag(false)
                Text("Monthly").tag(true)
            }
            .pickerStyle(.segmented)
            periodChart
            periodRows
            weightGoalEditor
            expenditureSummary
        }
    }

    var parsedTarget: Double? {
        Double(weightTarget.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(
            of: ",",
            with: "."
        ))
    }

    func saveGoal(remove: Bool) {
        let previous = goals.current
        let next = ProgressGoals(
            workoutDaysPerWeek: previous.workoutDaysPerWeek,
            weightChangeKgPerWeek: remove ? nil : parsedTarget
        )
        Task {
            if await goals.replace(next, ifCurrent: previous) {
                weightTarget = ""
            }
        }
    }
}
