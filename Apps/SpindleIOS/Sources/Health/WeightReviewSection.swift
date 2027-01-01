import Charts
import SpindleAnalytics
import SpindleDomain
import SwiftUI

struct WeightReviewSection: View {
    let report: BodyWeightReview
    let goal: BodyGoal?
    @State var monthly = false

    var body: some View {
        Section("Weight review") {
            Picker("Period", selection: $monthly) {
                Text("Weekly").tag(false)
                Text("Monthly").tag(true)
            }
            .pickerStyle(.segmented)
            periodChart
            periodRows
            if let goal {
                LabeledContent("Goal", value: goal.summary)
            }
            expenditureSummary
        }
    }

    @ViewBuilder
    private var expenditureSummary: some View {
        if let expenditure = report.estimatedExpenditureKcal {
            LabeledContent("Estimated expenditure", value: String(format: "%.0f kcal/day", expenditure))
            Text("Uses 28 days of logs. Water changes and missing meals can affect the estimate.")
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
        } else {
            Text("Expenditure appears once there are enough weigh-ins and calorie logs across 28 days.")
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
        }
    }
}
