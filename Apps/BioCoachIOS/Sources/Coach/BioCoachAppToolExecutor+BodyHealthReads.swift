import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func buildBodyHealthJSON() -> BYOKJSONValue {
        let trend = HistoricalAnalytics3DEngine.computeWeightTrend(
            readings: measurements.snapshot.dailyWeighIns(through: health.now(), calendar: health.calendar)
        )
        let weights = trend.suffix(10).map { point in
            let day = DailyHealthSnapshot.dayIdentifier(for: point.date, calendar: health.calendar)
            return BYOKJSONValue.object([
                "date": .string(day),
                "weight_kg": .number(point.scaleWeightKg),
                "trend_weight_kg": .number(point.trendWeightKg),
            ])
        }
        let snapshot = measurements.snapshot
        let review = BodyWeightReview.build(
            measurements: snapshot,
            nutrition: health.snapshots,
            referenceDate: health.now(),
            calendar: health.calendar
        )
        let bmi = HistoricalAnalytics3DEngine.bodyMassIndexTrend(measurements: snapshot)
        var result = [
            "weights": BYOKJSONValue.array(weights),
            "estimated_expenditure_kcal": review.estimatedExpenditureKcal.map(BYOKJSONValue.number) ?? .null,
            "weekly_weight_review": BYOKJSONValue.array(review.weeks.suffix(8).map(buildWeightReviewPeriod)),
            "monthly_weight_review": BYOKJSONValue
                .array(review.months.suffix(6).map(buildWeightReviewPeriod)),
            "latest_bmi": bmi.last.map { .number($0.primaryValue) } ?? .null,
            "bmi_history": BYOKJSONValue.array(bmi.suffix(10).map {
                .object([
                    "date": .string(DailyHealthSnapshot.dayIdentifier(
                        for: $0.date,
                        calendar: health.calendar
                    )),
                    "bmi": .number($0.primaryValue),
                ])
            }),
            "progress_photo_count": BYOKJSONValue.number(Double(snapshot.checkIns
                    .reduce(0) { $0 + $1.progressPhotoIDs.count })),
        ]
        result["latest_body_fat_method"] = snapshot.selectedTrend(for: .bodyFatPercent).last?.tapeMethod.map {
            .string($0.rawValue)
        } ?? .null
        appendMeasurementKinds(to: &result, snapshot: snapshot)
        result["expenditure_evidence"] = expenditureEvidence(review.expenditure)
        result["data_quality_flags"] = .array(bodyDataQualityFlags(snapshot).map(BYOKJSONValue.string))
        return .object(result)
    }

    private func expenditureEvidence(_ estimate: BodyWeightReview.Expenditure?) -> BYOKJSONValue {
        guard let estimate else { return .null }
        let interval = estimate.approximate95PercentIntervalKcal
        return .object([
            "intake_sample_days": .number(Double(estimate.intakeDays)),
            "weigh_in_sample_days": .number(Double(estimate.weighInDays)),
            "approximate_95_percent_interval_kcal": .array([
                .number(interval.lowerBound),
                .number(interval.upperBound),
            ]),
            "interval_scope": .string(
                "Sampling uncertainty. Logging and measurement bias are outside this interval."
            ),
        ])
    }

    func buildWeightReviewPeriod(_ period: BodyWeightReview.Period) -> BYOKJSONValue {
        .object([
            "start": .string(DailyHealthSnapshot.dayIdentifier(for: period.start, calendar: health.calendar)),
            "average_kg": period.averageWeightKg.map { .number($0) } ?? .null,
            "change_kg": period.changeKg.map { .number($0) } ?? .null,
            "weigh_in_days": .number(Double(period.weighInDays)),
            "average_intake_kcal": period.averageIntakeKcal.map { .number($0) } ?? .null,
            "intake_days": .number(Double(period.intakeDays)),
            "average_protein_g": period.averageProteinGrams.map { .number($0) } ?? .null,
            "average_carbs_g": period.averageCarbohydratesGrams.map { .number($0) } ?? .null,
            "average_fat_g": period.averageFatGrams.map { .number($0) } ?? .null,
        ])
    }

    private func appendMeasurementKinds(
        to result: inout [String: BYOKJSONValue],
        snapshot: MeasurementCheckInSnapshot
    ) {
        for kind in BodyMeasurementKind.allCases {
            let readings = snapshot.selectedTrend(for: kind)
            result["latest_\(kind.coachField)"] = readings.last.map { .number($0.value) } ?? .null
            result["\(kind.coachField)_history"] = .array(readings.suffix(10).map {
                let day = DailyHealthSnapshot.dayIdentifier(for: $0.recordedAt, calendar: health.calendar)
                return .object(["date": .string(day), "value": .number($0.value)])
            })
        }
    }
}
