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
        let dayID = health.currentDayId
        let rows = health.snapshots.suffix(days).map { healthDayJSON($0, currentDayID: dayID) }
        let bodySummary = buildBodyHealthJSON()
        let wellnessSummary = buildWellnessHealthJSON()
        return BYOKToolExecutionOutcome(
            output: .object([
                "timezone": .string(health.calendar.timeZone.identifier),
                "days": .array(rows),
                "nutrition_targets": .object(nutritionGoalJSON()),
                "body_metrics": bodySummary,
                "recovery_baselines": recoveryBaselines(),
                "hydration_and_caffeine": wellnessSummary,
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_health",
                title: "Read health data",
                detail: "\(rows.count) day\(rows.count == 1 ? "" : "s")"
            )
        )
    }

    private func recoveryBaselines() -> BYOKJSONValue {
        let calendar = health.calendar
        let today = health.currentDayStart
        func window(_ days: Int) -> BYOKJSONValue {
            let start = calendar.date(byAdding: .day, value: -days, to: today) ?? today
            let rows = health.snapshots.filter { start <= $0.day && $0.day < today }
            func summarize(_ samples: [Double]) -> BYOKJSONValue {
                let average = samples.isEmpty ? BYOKJSONValue
                    .null : .number(samples.reduce(0, +) / Double(samples.count))
                return .object(["mean": average, "sample_days": .number(Double(samples.count))])
            }
            return .object([
                "hrv_ms": summarize(rows.compactMap(\.hrvMilliseconds)),
                "resting_hr_bpm": summarize(rows.compactMap(\.restingHeartRateBpm)),
            ])
        }
        return .object(["last_7_complete_days": window(7), "last_30_complete_days": window(30)])
    }
}
