import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func readRoutines(args: [String: BYOKJSONValue]) -> BYOKToolExecutionOutcome {
        let query = args["search_exercise"]?.stringValue ?? ""
        let routineList: [BYOKJSONValue] = fitNotes.routines.map { routine in
            .object([
                "id": .string(routine.id.uuidString),
                "name": .string(routine.name),
                "exercises": .array(routine.exercises.map { ex in
                    .object([
                        "name": .string(ex.exerciseName),
                        "sets": .number(Double(ex.defaultSets)),
                        "reps": .number(Double(ex.defaultReps)),
                        "rest_seconds": .number(Double(ex.restSeconds)),
                        "max_reps": ex.maximumReps.map { .number(Double($0)) } ?? .null,
                        "target_rir": ex.targetRIR.map { .number(Double($0)) } ?? .null,
                        "load_kg": ex.defaultLoadKg.map { .number($0) } ?? .null,
                    ])
                }),
            ])
        }
        let catalogMatches = query.isEmpty ? [] : ExerciseCatalog.search(query: query).prefix(12).map {
            BYOKJSONValue.string("\($0.name) (\($0.primaryMuscle.displayName), \($0.equipment.displayName))")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["routines": .array(routineList), "catalog_matches": .array(catalogMatches)]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_routines",
                title: "Read routines",
                detail: "\(fitNotes.routines.count) saved"
            )
        )
    }

    func readHealth(args: [String: BYOKJSONValue]) -> BYOKToolExecutionOutcome {
        let days = max(1, min(args["days"]?.intValue ?? 7, 30))
        let rows: [BYOKJSONValue] = health.snapshots.suffix(days).map { snap in
            .object([
                "day": .string(snap.id),
                "steps": snap.measuredSteps.map { .number(Double($0)) } ?? .null,
                "sleep_hours": snap.sleep.map { .number($0.durationHours) } ?? .null,
                "hrv_ms": snap.heart?.hrvMilliseconds.map { .number($0) } ?? .null,
                "rhr_bpm": snap.heart?.restingHeartRateBpm.map { .number($0) } ?? .null,
                "calories": snap.nutrition.map { .number(Double($0.caloriesKcal)) } ?? .null,
                "protein_g": snap.nutrition.map { .number($0.proteinGrams) } ?? .null,
                "mood": snap.mood.map { .number(Double($0.moodScore)) } ?? .null,
                "energy": snap.mood.map { .number(Double($0.energyScore)) } ?? .null,
                "stress": snap.mood.map { .number(Double($0.stressScore)) } ?? .null,
                "tags": .array((snap.mood?.tags ?? []).map { .string($0) }),
            ])
        }
        let bodySummary = buildBodyHealthJSON()
        let wellnessSummary = buildWellnessHealthJSON()
        return BYOKToolExecutionOutcome(
            output: .object([
                "days": .array(rows),
                "body_metrics": bodySummary,
                "hydration_and_caffeine": wellnessSummary,
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_health",
                title: "Read health data",
                detail: "\(rows.count) day\(rows.count == 1 ? "" : "s")"
            )
        )
    }

    private func buildBodyHealthJSON() -> BYOKJSONValue {
        let trend = HistoricalAnalytics3DEngine.computeWeightTrend(
            readings: measurements.snapshot.dailyWeighIns(through: health.now(), calendar: health.calendar)
        )
        let weights: [BYOKJSONValue] = trend.suffix(10).map { pt in
            let day = DailyHealthSnapshot.dayIdentifier(for: pt.date, calendar: .current)
            return .object([
                "date": .string(day),
                "weight_kg": .number(pt.scaleWeightKg),
                "trend_weight_kg": .number(pt.trendWeightKg),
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
        var result: [String: BYOKJSONValue] = [
            "weights": .array(weights),
            "estimated_expenditure_kcal": review.estimatedExpenditureKcal.map { .number($0) } ?? .null,
            "weekly_weight_review": .array(review.weeks.suffix(8).map(buildWeightReviewPeriod)),
            "monthly_weight_review": .array(review.months.suffix(6).map(buildWeightReviewPeriod)),
            "latest_body_fat_method": snapshot.selectedTrend(for: .bodyFatPercent).last?.tapeMethod.map {
                .string($0.rawValue)
            } ?? .null,
            "latest_bmi": bmi.last.map { .number($0.primaryValue) } ?? .null,
            "bmi_history": .array(bmi.suffix(10).map {
                .object(["date": .string($0.label), "bmi": .number($0.primaryValue)])
            }),
            "progress_photo_count": .number(Double(snapshot.checkIns
                    .reduce(0) { $0 + $1.progressPhotoIDs.count })),
        ]
        for kind in BodyMeasurementKind.allCases {
            let readings = snapshot.selectedTrend(for: kind)
            result["latest_\(kind.coachField)"] = readings.last.map { .number($0.value) } ?? .null
            result["\(kind.coachField)_history"] = .array(readings.suffix(10).map {
                let day = DailyHealthSnapshot.dayIdentifier(for: $0.recordedAt, calendar: .current)
                return .object(["date": .string(day), "value": .number($0.value)])
            })
        }
        return .object(result)
    }

    private func buildWeightReviewPeriod(_ period: BodyWeightReview.Period) -> BYOKJSONValue {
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

    private func buildWellnessHealthJSON() -> BYOKJSONValue {
        let iso = ISO8601DateFormatter()
        let takenIDs = wellness.todayTakenSupplementIDs()
        let stack: [BYOKJSONValue] = wellness.snapshot.allSupplements.map { item in
            .object([
                "name": .string(item.name),
                "dose": .string("\(item.amount) \(item.unit)"),
                "timing": .string(item.timingSlot.rawValue),
                "taken_today": .bool(takenIDs.contains(item.id)),
            ])
        }
        let caffeineLogs: [BYOKJSONValue] = wellness.todayCaffeineLogs().map { log in
            .object([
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

    func readSchedule() async -> BYOKToolExecutionOutcome {
        let plans = await loadPlansSafe()
        let items: [BYOKJSONValue] = plans.map { plan in
            .object([
                "id": .string(plan.id.uuidString),
                "kind": .string(plan.activityKind.rawValue),
                "start": .string(ISO8601DateFormatter().string(from: plan.startDate)),
                "duration_minutes": .number(Double(plan.durationMinutes)),
            ])
        }
        return BYOKToolExecutionOutcome(
            output: .object(["schedule": .array(items)]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_schedule",
                title: "Read schedule",
                detail: "\(items.count) planned"
            )
        )
    }
}
