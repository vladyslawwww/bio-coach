import Foundation
import SpindleAnalytics
import SpindleClew
import SpindleDomain

extension SpindleAppToolExecutor {
    func goalsJSON() -> [String: BYOKJSONValue] {
        let settings = goals.settings
        let input = routineInput(at: health.now())
        var report: [String: BYOKJSONValue] = [
            "daily_steps": .number(Double(settings.pillars.dailyStepGoal)),
            "workouts_per_week": .number(Double(settings.pillars.weeklyWorkoutTarget)),
            "check_ins_per_week": .number(Double(settings.pillars.weeklyCheckInTarget)),
            "sleep_hours": .number(settings.pillars.sleepHoursGoal),
            "food": .object(nutritionGoalJSON()),
            "last_four_weeks": .object(Dictionary(uniqueKeysWithValues: PillarKind.allCases.dropFirst().map {
                ($0.rawValue, .string(GoalBaseline(input: input).advice(for: $0, goal: settings.pillars)))
            })),
            "what_fills_each_pillar": .object(Dictionary(uniqueKeysWithValues: PillarKind.allCases.map {
                ($0.rawValue, .string(PillarExplanation($0, goal: settings.pillars).text))
            })),
            "result": .null,
        ]
        guard let body = GoalPlan.Body(input: input) else { return report }
        report["current_weight_kg"] = .number(body.weightKg)
        report["current_waist_cm"] = body.waistCm.map(BYOKJSONValue.number) ?? .null
        report["fastest_loss_per_week"] = .number(GoalPlan.fastestPace(losing: true, body: body).pace)
        report["fastest_gain_per_week"] = .number(GoalPlan.fastestPace(losing: false, body: body).pace)
        report["lowest_target_weight_kg"] = GoalPlan.lowestTarget(.weight, body: body)
            .map(BYOKJSONValue.number) ?? .null
        report["daily_use_kcal_measured"] = body.measuredKcal.map { .number($0.rounded()) } ?? .null
        if let result = settings.result {
            report["result"] = .object(resultJSON(result, body: body, input: input))
        }
        return report
    }

    private func resultJSON(
        _ result: BodyGoal, body: GoalPlan.Body, input: HistoricalAnalytics3DEngine.Input
    ) -> [String: BYOKJSONValue] {
        let dates = body.value(result.measure).flatMap {
            GoalPlan.expectedDates(for: result, from: $0, now: input.referenceDate, calendar: input.calendar)
        }
        func day(_ date: Date?) -> BYOKJSONValue {
            date
                .map { .string(DailyHealthSnapshot.dayIdentifier(for: $0, calendar: input.calendar)) } ??
                .null
        }
        return [
            "measure": .string(result.measure.rawValue),
            "start": .number(result.start),
            "target": .number(result.target),
            "change_per_week": .number(result.changePerWeek),
            "likely_from": day(dates?.lowerBound),
            "likely_to": day(dates?.upperBound),
        ]
    }
}
