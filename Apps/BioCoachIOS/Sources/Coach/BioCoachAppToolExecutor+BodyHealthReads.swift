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
            let day = DailyHealthSnapshot.dayIdentifier(for: point.date, calendar: .current)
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
                .object(["date": .string($0.label), "bmi": .number($0.primaryValue)])
            }),
            "progress_photo_count": BYOKJSONValue.number(Double(snapshot.checkIns
                    .reduce(0) { $0 + $1.progressPhotoIDs.count })),
        ]
        result["latest_body_fat_method"] = snapshot.selectedTrend(for: .bodyFatPercent).last?.tapeMethod.map {
            .string($0.rawValue)
        } ?? .null
        appendMeasurementKinds(to: &result, snapshot: snapshot)
        return .object(result)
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

    func buildWellnessHealthJSON() -> BYOKJSONValue {
        let iso = ISO8601DateFormatter()
        let takenIDs = wellness.todayTakenSupplementIDs()
        let stack = wellness.snapshot.allSupplements.map { item in
            BYOKJSONValue.object([
                "name": .string(item.name),
                "dose": .string("\(item.amount) \(item.unit)"),
                "timing": .string(item.timingSlot.rawValue),
                "taken_today": .bool(takenIDs.contains(item.id)),
            ])
        }
        let caffeineLogs = wellness.todayCaffeineLogs().map { log in
            BYOKJSONValue.object([
                "id": .string(log.id.uuidString),
                "mg": .number(Double(log.milligrams)),
                "source": .string(log.displaySourceName),
                "serving_ml": log.servingMillilitres.map { .number(Double($0)) } ?? .null,
                "logged_at": .string(iso.string(from: log.loggedAt)),
            ])
        }
        let policy = wellness.snapshot.effectiveCaffeinePolicy
        return .object([
            "water_bottle_ml": .number(Double(wellness.todayBottleSizeMl)),
            "water_daily_bottle_goal": .number(Double(wellness.todayBottleGoal)),
            "water_today_effective_ml": .number(Double(wellness.todayEffectiveWaterMl())),
            "water_today_bottles": .number(wellness.todayBottlesCompleted()),
            "supplement_stack": .array(stack),
            "caffeine_today_mg": .number(Double(wellness.todayCaffeineMg())),
            "caffeine_daily_limit_mg": .number(Double(policy.dailyLimitMg)),
            "caffeine_cutoff_hour": .number(Double(policy.cutoffMinuteOfDay / 60)),
            "caffeine_estimated_bedtime_mg": .number(Double(wellness.estimatedBedtimeCaffeineMg())),
            "caffeine_today_logs": .array(caffeineLogs),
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
                let day = DailyHealthSnapshot.dayIdentifier(for: $0.recordedAt, calendar: .current)
                return .object(["date": .string(day), "value": .number($0.value)])
            })
        }
    }
}
