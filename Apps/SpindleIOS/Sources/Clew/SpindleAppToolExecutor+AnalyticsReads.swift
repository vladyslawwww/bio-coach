import Foundation
import SpindleAnalytics
import SpindleClew
import SpindleDomain

extension SpindleAppToolExecutor {
    func readDeepAnalytics(args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let lens = args["lens"]?.stringValue.flatMap(AnalyticsLens.init(rawValue:)) ?? .training
        let range = args["range"]?.stringValue.flatMap(AnalyticsTimeRange.init(rawValue:)) ?? .month
        let muscle = args["muscle"]?.stringValue.flatMap(MuscleGroup.init(named:))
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
                cardio: cardio.sessions,
                referenceDate: lens == .training ? Date() : health.now(),
                calendar: health.calendar,
                trainingMuscle: muscle
            )
        )
        let peaks: [BYOKJSONValue] = report.bars
            .sorted { $0.normalizedHeight > $1.normalizedHeight }
            .prefix(8)
            .map { .object(["label": .string($0.headline), "detail": .string($0.detail)]) }
        return await BYOKToolExecutionOutcome(
            output: .object([
                "lens": .string(lens.rawValue),
                "muscle": muscle.map { .string($0.displayName) } ?? .null,
                "range": .string(range.shortLabel),
                "timezone": .string(health.calendar.timeZone.identifier),
                "insight": .string(report.summaryInsight),
                "kpis": .array(report.kpis.map(encodeAnalyticsKPI)),
                "top_data_points": .array(peaks),
                "patterns": .array(healthPatterns().map(encodePattern)),
            ]),
            actionRecord: ClewToolActionRecord(
                toolName: "get_deep_analytics",
                title: "Analyzed \(lens.title) (\(range.shortLabel))",
                detail: report.summaryInsight
            )
        )
    }

    func healthPatterns() async -> [CorrelationFinding] {
        await PatternScan.patterns(in: PatternFinder.Input(
            snapshots: health.snapshots,
            sessions: trainingStore.state.history,
            cardio: cardio.sessions,
            caffeine: wellness.snapshot.caffeineLogs,
            now: health.now(),
            calendar: health.calendar
        ))
    }

    private func encodePattern(_ finding: CorrelationFinding) -> BYOKJSONValue {
        .object([
            "id": .string(finding.id),
            "link": .string(finding.detail),
            "days_compared": .number(Double(finding.daysCompared)),
            "hidden_by_user": .bool(HiddenPatterns.ids.contains(finding.id)),
        ])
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
}
