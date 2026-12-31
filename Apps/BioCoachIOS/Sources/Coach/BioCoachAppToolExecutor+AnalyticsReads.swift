import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func readDeepAnalytics(args: [String: BYOKJSONValue]) -> BYOKToolExecutionOutcome {
        let lens = args["lens"]?.stringValue.flatMap(AnalyticsLens.init(rawValue:)) ?? .training
        let range = args["range"]?.stringValue.flatMap(AnalyticsTimeRange.init(rawValue:)) ?? .month
        let muscle = requestedMuscle(named: args["muscle"]?.stringValue)
        if lens == .training, args["muscle"] != nil, muscle == nil {
            return errorOutcome(
                tool: "get_deep_analytics",
                message: "Choose a recognized training muscle group."
            )
        }
        let report = HistoricalAnalytics3DEngine.buildReport(
            lens: lens,
            range: range,
            input: HistoricalAnalytics3DEngine.Input(
                workouts: trainingStore.state.history,
                healthSnapshots: health.snapshots,
                wellnessSnapshot: wellness.snapshot,
                measurements: measurements.snapshot,
                referenceDate: lens == .training ? Date() : health.now(),
                calendar: health.calendar,
                trainingMuscle: muscle
            )
        )
        let peaks: [BYOKJSONValue] = report.bars
            .sorted { $0.normalizedHeight > $1.normalizedHeight }
            .prefix(8)
            .map { .object(["label": .string($0.headline), "detail": .string($0.detail)]) }
        return BYOKToolExecutionOutcome(
            output: .object([
                "lens": .string(lens.rawValue),
                "muscle": muscle.map { .string($0.displayName) } ?? .null,
                "range": .string(range.shortLabel),
                "timezone": .string(health.calendar.timeZone.identifier),
                "insight": .string(report.summaryInsight),
                "kpis": .array(report.kpis.map(encodeAnalyticsKPI)),
                "top_data_points": .array(peaks),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_deep_analytics",
                title: "Analyzed \(lens.title) (\(range.shortLabel))",
                detail: report.summaryInsight
            )
        )
    }

    private func encodeAnalyticsKPI(_ metric: AnalyticsKPI) -> BYOKJSONValue {
        .object([
            "id": .string(metric.id),
            "title": .string(metric.title),
            "value": metric.numericValue.map(BYOKJSONValue.number) ?? .null,
            "unit": metric.unit.map(BYOKJSONValue.string) ?? .null,
            "display": .string(metric.value),
        ])
    }

    private func requestedMuscle(named name: String?) -> MuscleGroup? {
        guard let name else { return nil }
        return MuscleGroup.allCases.first {
            $0.rawValue.caseInsensitiveCompare(name) == .orderedSame
                || $0.displayName.caseInsensitiveCompare(name) == .orderedSame
        }
    }
}
