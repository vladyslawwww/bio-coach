import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func readDeepAnalytics(args: [String: BYOKJSONValue]) -> BYOKToolExecutionOutcome {
        let lens = args["lens"]?.stringValue.flatMap(AnalyticsLens.init(rawValue:)) ?? .training
        let range = args["range"]?.stringValue.flatMap(AnalyticsTimeRange.init(rawValue:)) ?? .month
        let report = HistoricalAnalytics3DEngine.buildReport(
            lens: lens,
            range: range,
            input: HistoricalAnalytics3DEngine.Input(
                workouts: trainingStore.state.history,
                healthSnapshots: health.snapshots,
                wellnessSnapshot: wellness.snapshot,
                measurements: measurements.snapshot,
                referenceDate: Date()
            )
        )
        let kpis: [BYOKJSONValue] = report.kpis.map {
            .object(["title": .string($0.title), "value": .string($0.value)])
        }
        let peaks: [BYOKJSONValue] = report.bars
            .sorted { $0.normalizedHeight > $1.normalizedHeight }
            .prefix(8)
            .map { .object(["label": .string($0.headline), "detail": .string($0.detail)]) }
        return BYOKToolExecutionOutcome(
            output: .object([
                "lens": .string(lens.rawValue),
                "range": .string(range.shortLabel),
                "insight": .string(report.summaryInsight),
                "kpis": .array(kpis),
                "top_data_points": .array(peaks),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_deep_analytics",
                title: "Analyzed \(lens.title) (\(range.shortLabel))",
                detail: report.summaryInsight
            )
        )
    }
}
