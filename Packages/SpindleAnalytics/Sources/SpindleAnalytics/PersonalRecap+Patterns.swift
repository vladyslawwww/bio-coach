import Foundation
import SpindleDomain

extension PersonalRecap {
    // MARK: - 5. Body change

    static func bodyPage(context: PeriodContext) -> Page? {
        let measure = context.bodyGoal?.measure ?? .weight
        let kind = measure.kind
        let cal = context.input.calendar
        let daily = periodBodyAverages(kind: kind, context: context)
        guard let first = daily.first, let last = daily.last else { return nil }
        let spanDays = cal.dateComponents([.day], from: first.day, to: last.day).day ?? 0
        guard spanDays >= 7 else { return nil }
        let delta = ((last.value - first.value) * 10).rounded() / 10
        guard abs(delta) >= 0.3 else { return nil }

        let unit = kind.unit
        let verb = bodyDirectionWord(measure: measure, delta: delta)
        let changeText = "\(formatMetric(abs(delta))) \(unit)"
        let startText = "\(formatMetric(first.value)) \(unit)"
        let endText = "\(formatMetric(last.value)) \(unit)"
        return Page(
            id: "body-change",
            eyebrow: context.label,
            headline: "\(changeText) \(verb).",
            detail: "From \(startText) to \(endText) across \(daily.count) check-ins.",
            pillar: .food,
            scene: .weighIn,
            facts: ["\(kind.displayName) moved from \(startText) to \(endText) across \(daily.count) days"]
        )
    }

    private static func bodyDirectionWord(measure: BodyGoal.Measure, delta: Double) -> String {
        if delta < 0 {
            return measure == .weight ? "lighter" : "smaller"
        }
        return measure == .weight ? "heavier" : "larger"
    }

    private static func periodBodyAverages(
        kind: BodyMeasurementKind,
        context: PeriodContext
    ) -> [(day: Date, value: Double)] {
        let cal = context.input.calendar
        let selected: [BodyMeasurementReading] = context.input.measurements.checkIns.compactMap { checkIn in
            let valid = checkIn.readings.filter {
                $0.kind == kind && context.contains($0.recordedAt) && kind.accepts($0.value)
            }
            let manual = valid.filter { $0.source == .manualEntry }
            let pool = manual.isEmpty ? valid : manual
            return pool.max { ($0.recordedAt, $0.id.uuidString) < ($1.recordedAt, $1.id.uuidString) }
        }
        let grouped = Dictionary(grouping: selected) { cal.startOfDay(for: $0.recordedAt) }
        return grouped.compactMap { day, items -> (day: Date, value: Double)? in
            BodyWeightReview.average(items.map(\.value)).map { (day, $0) }
        }.sorted { $0.day < $1.day }
    }

    // MARK: - 6. Observed patterns (distinguishes pattern from cause)

    static func patternPage(context: PeriodContext) -> Page? {
        let snapshots = context.input.healthSnapshots.filter { context.contains($0.day) }
        if let finding = CausalityCorrelationEngine().analyzeHealthPatterns(snapshots: snapshots).first {
            return Page(
                id: "pattern-\(finding.id)",
                eyebrow: "You may not know",
                headline: "\(finding.triggerSummary).",
                detail: "\(finding.outcomeSummary) (seen across \(finding.sampleSize) days). "
                    + "A pattern, not proof.",
                pillar: .sleep,
                scene: .checkIn,
                isPattern: true,
                facts: [
                    "Observed pattern (not proof of cause): \(finding.triggerSummary) — "
                        + finding.outcomeSummary,
                    "Sample size: \(finding.sampleSize) days",
                ]
            )
        }
        return hydrationPatternPage(context: context)
    }

    private static func hydrationPatternPage(context: PeriodContext) -> Page? {
        let waterByDay = hydrationByDay(context: context)
        let trainingDays = trainingDaySet(context: context)
        let onTraining = waterByDay.filter { trainingDays.contains($0.key) }.values
        let onRest = waterByDay.filter { !trainingDays.contains($0.key) }.values
        guard onTraining.count >= 2, onRest.count >= 2, waterByDay.count >= 6 else { return nil }
        let trainAvg = Double(onTraining.reduce(0, +)) / Double(onTraining.count)
        let restAvg = Double(onRest.reduce(0, +)) / Double(onRest.count)
        guard abs(trainAvg - restAvg) >= 350 else { return nil }

        let moreOnTraining = trainAvg > restAvg
        let trainText = "\(Int(trainAvg.rounded()).formatted()) mL"
        let restText = "\(Int(restAvg.rounded()).formatted()) mL"
        return Page(
            id: "pattern-hydration",
            eyebrow: "You may not know",
            headline: moreOnTraining ? "You drink more on training days." : "You drink more on rest days.",
            detail: "Seen across \(waterByDay.count) logged days. A pattern, not proof.",
            pillar: .food,
            scene: .drink,
            bars: hydrationBars(
                trainAvg: trainAvg,
                restAvg: restAvg,
                trainText: trainText,
                restText: restText
            ),
            isPattern: true,
            facts: [
                "Observed pattern (not proof of cause): training-day hydration \(trainText) "
                    + "vs rest-day \(restText)",
                "Sample size: \(waterByDay.count) days",
            ]
        )
    }

    private static func hydrationByDay(context: PeriodContext) -> [Date: Int] {
        let cal = context.input.calendar
        var byDay: [Date: Int] = [:]
        for log in context.input.wellnessSnapshot.waterLogs where context.contains(log.loggedAt) {
            let day = cal.startOfDay(for: log.loggedAt)
            byDay[day, default: 0] += log.effectiveHydrationMillilitres
        }
        return byDay
    }

    private static func trainingDaySet(context: PeriodContext) -> Set<Date> {
        let cal = context.input.calendar
        return Set(
            context.input.workouts
                .filter { context.contains($0.startedAt) && $0.sets.contains { !$0.isWarmup } }
                .map { cal.startOfDay(for: $0.startedAt) }
        )
    }

    private static func hydrationBars(
        trainAvg: Double,
        restAvg: Double,
        trainText: String,
        restText: String
    ) -> [Bar] {
        let higher = max(trainAvg, restAvg)
        let moreOnTraining = trainAvg > restAvg
        return [
            Bar(
                id: "water-train",
                label: "Training",
                valueText: trainText,
                fill: trainAvg / higher,
                pillar: .food,
                isMuted: !moreOnTraining
            ),
            Bar(
                id: "water-rest",
                label: "Rest",
                valueText: restText,
                fill: restAvg / higher,
                pillar: .food,
                isMuted: moreOnTraining
            ),
        ]
    }

    // MARK: - Comparisons and shared movement helpers

    struct Comparison {
        let text: String
        let bars: [Bar]
        let facts: [String]
    }

    static func priorDistanceComparison(context: PeriodContext, currentKm: Double) -> Comparison? {
        guard
            let prevAnchor = previousPeriodAnchor(
                kind: context.kind, from: context.bounds.start, calendar: context.input.calendar
            ),
            let prevBounds = periodBounds(
                kind: context.kind, containing: prevAnchor, calendar: context.input.calendar
            )
        else { return nil }
        let prior = periodDistanceKm(from: prevBounds.start, through: prevBounds.end, input: context.input)
        let minDays = context.kind == .week ? 2 : 3
        guard prior.days >= minDays, prior.km > 0 else { return nil }
        let delta = ((currentKm - prior.km) * 10).rounded() / 10
        guard abs(delta) >= 0.5, context.isComplete || delta > 0 else { return nil }
        let prevLabel = formatPeriodLabel(
            kind: context.kind, bounds: prevBounds, calendar: context.input.calendar
        )
        let peak = max(currentKm, prior.km)
        return Comparison(
            text: "\(formatMetric(abs(delta))) km \(delta > 0 ? "more" : "less") than in \(prevLabel).",
            bars: [
                Bar(
                    id: "dist-prev",
                    label: "Before",
                    valueText: "\(formatMetric(prior.km)) km",
                    fill: prior.km / peak,
                    pillar: .movement,
                    isMuted: true
                ),
                Bar(
                    id: "dist-now",
                    label: context.kind.shortTitle,
                    valueText: "\(formatMetric(currentKm)) km",
                    fill: currentKm / peak,
                    pillar: .movement
                ),
            ],
            facts: ["Previous \(context.kind.rawValue) distance: \(formatMetric(prior.km)) km"]
        )
    }

    static func priorStepsComparison(context: PeriodContext, currentTotal: Int) -> Comparison? {
        guard
            let prevAnchor = previousPeriodAnchor(
                kind: context.kind, from: context.bounds.start, calendar: context.input.calendar
            ),
            let prevBounds = periodBounds(
                kind: context.kind, containing: prevAnchor, calendar: context.input.calendar
            )
        else { return nil }
        let prior = periodSteps(from: prevBounds.start, through: prevBounds.end, input: context.input)
        let minDays = context.kind == .week ? 2 : 5
        guard prior.days >= minDays, prior.total > 0 else { return nil }
        let delta = currentTotal - prior.total
        guard abs(delta) >= 1000, context.isComplete || delta > 0 else { return nil }
        let peak = Double(max(currentTotal, prior.total))
        return Comparison(
            text: "\(abs(delta).formatted()) \(delta > 0 ? "more" : "fewer") "
                + "than the previous \(context.kind.rawValue).",
            bars: [
                Bar(
                    id: "steps-prev",
                    label: "Before",
                    valueText: prior.total.formatted(),
                    fill: Double(prior.total) / peak,
                    pillar: .movement,
                    isMuted: true
                ),
                Bar(
                    id: "steps-now",
                    label: context.kind.shortTitle,
                    valueText: currentTotal.formatted(),
                    fill: Double(currentTotal) / peak,
                    pillar: .movement
                ),
            ],
            facts: ["Previous \(context.kind.rawValue) steps: \(prior.total.formatted())"]
        )
    }

    static func periodSteps(
        from start: Date,
        through end: Date,
        input: HistoricalAnalytics3DEngine.Input
    ) -> (total: Int, days: Int) {
        let cal = input.calendar
        var byDay: [Date: Int] = [:]
        for snapshot in input.healthSnapshots where snapshot.day >= start && snapshot.day <= end {
            guard let steps = snapshot.measuredSteps, steps > 0 else { continue }
            let day = cal.startOfDay(for: snapshot.day)
            byDay[day] = max(byDay[day] ?? 0, steps)
        }
        let total = byDay.values.reduce(0) { sum, val in
            let (next, overflow) = sum.addingReportingOverflow(val)
            return overflow ? Int.max : next
        }
        return (total, byDay.count)
    }

    static func periodDistanceKm(
        from start: Date,
        through end: Date,
        input: HistoricalAnalytics3DEngine.Input
    ) -> (km: Double, days: Int) {
        let dailyMm = ProgressMilestones.onFootDailyMillimeters(input: input, from: start, through: end)
        let totalMm = dailyMm.values.reduce(0) { sum, mm in
            let (next, overflow) = sum.addingReportingOverflow(mm)
            return overflow ? Int.max : next
        }
        let km = (Double(totalMm) / 100_000.0).rounded() / 10.0
        return (km, dailyMm.count)
    }

    static func scene(for pillar: PillarKind) -> NextAction {
        switch pillar {
        case .food: .eat
        case .movement: .walk
        case .strength: .train
        case .mind: .checkIn
        case .sleep: .rest
        }
    }

    static func formatMetric(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded.formatted(.number.precision(.fractionLength(0 ... 1)))
    }
}
