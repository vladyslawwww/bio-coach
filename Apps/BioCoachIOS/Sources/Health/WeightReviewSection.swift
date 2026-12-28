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
            let periods = monthly ? report.months : report.weeks
            if periods.isEmpty {
                Text("Log weigh-ins or connect Apple Health to see your averages.")
                    .foregroundStyle(.secondary)
            }
            let averages = periods.suffix(12).filter { $0.averageWeightKg != nil }
            if averages.count > 1 {
                Chart(averages) { period in
                    if let value = period.averageWeightKg {
                        LineMark(x: .value("Period", period.start), y: .value("Avg kg", value))
                            .symbol(.circle)
                            .foregroundStyle(BioColor.physique)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 140)
                .accessibilityLabel("Average weight by \(monthly ? "month" : "week")")
            }
            if !monthly, let goal = goals.current.weightChangeKgPerWeek {
                LabeledContent("Weekly change goal", value: String(format: "%+.2f kg", goal))
            }
            ForEach(Array(periods.suffix(6).reversed())) { period in
                VStack(alignment: .leading, spacing: 4) {
                    Text(period.start, format: .dateTime.month(.abbreviated).day())
                        .font(.subheadline.weight(.semibold))
                    Text(summary(period))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    let macros = macroSummary(period)
                    if !macros.isEmpty {
                        Text(macros).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            DisclosureGroup("Weight Change Goal") {
                TextField("kg per week, e.g. 0 to maintain", text: $weightTarget)
                    .keyboardType(.numbersAndPunctuation)
                Button("Save Weight Goal") { saveGoal(remove: false) }
                    .disabled(parsedTarget.map { !(-2 ... 2).contains($0) } ?? true)
                if goals.current.weightChangeKgPerWeek != nil {
                    Button("Clear Weight Goal") { saveGoal(remove: true) }
                }
                if let status = goals.status {
                    Text(status).foregroundStyle(.secondary)
                }
            }
            if let expenditure = report.estimatedExpenditureKcal {
                LabeledContent("Estimated expenditure", value: String(format: "%.0f kcal/day", expenditure))
                Text(
                    "Uses 28 days of logs. Water changes and missing meals can affect the estimate."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            } else {
                Text("Expenditure appears once there are enough weigh-ins and calorie logs across 28 days.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var parsedTarget: Double? {
        Double(weightTarget.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(
            of: ",",
            with: "."
        ))
    }

    private func saveGoal(remove: Bool) {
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

    private func macroSummary(_ period: BodyWeightReview.Period) -> String {
        [
            period.averageProteinGrams.map { String(format: "%.0f g protein", $0) },
            period.averageCarbohydratesGrams.map { String(format: "%.0f g carbs", $0) },
            period.averageFatGrams.map { String(format: "%.0f g fat", $0) },
        ].compactMap(\.self).joined(separator: " · ")
    }

    private func summary(_ period: BodyWeightReview.Period) -> String {
        [
            period.averageWeightKg.map { String(format: "%.1f kg avg · %d days", $0, period.weighInDays) },
            period.changeKg.map { String(format: "%+.2f kg", $0) },
            period.averageIntakeKcal.map { String(format: "%.0f kcal avg · %d days", $0, period.intakeDays) },
        ].compactMap(\.self).joined(separator: " · ")
    }
}
