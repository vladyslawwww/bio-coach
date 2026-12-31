import SpindleAnalytics
import SwiftUI

extension WeightReviewSection {
    var weightGoalEditor: some View {
        Group {
            if !monthly, let goal = goals.current.weightChangeKgPerWeek {
                LabeledContent("Weekly change goal", value: String(format: "%+.2f kg", goal))
            }
            DisclosureGroup("Weight change goal") {
                TextField("kg per week, e.g. 0 to maintain", text: $weightTarget)
                    .keyboardType(.numbersAndPunctuation)
                Button("Save weight goal") { saveGoal(remove: false) }
                    .disabled(parsedTarget.map { !(-2 ... 2).contains($0) } ?? true)
                if goals.current.weightChangeKgPerWeek != nil {
                    Button("Clear weight goal") { saveGoal(remove: true) }
                }
                if let status = goals.status {
                    Text(status).foregroundStyle(SpindlePalette.inkMuted)
                }
            }
        }
    }

    var expenditureSummary: some View {
        Group {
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
}
