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
                        "cue": ex.coachingCue.map(BYOKJSONValue.string) ?? .null,
                        "video": ex.demoVideo.map(BYOKJSONValue.string) ?? .null,
                        "image": ex.demoImage.map(BYOKJSONValue.string) ?? .null,
                        "source": ex.demoSource.map(BYOKJSONValue.string) ?? .null,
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
