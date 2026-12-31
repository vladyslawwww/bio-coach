import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    private static let mesocycleFeedbackItem: BYOKJSONValue = .object([
        "type": .string("object"),
        "properties": .object([
            "muscleGroup": prop("string", "Muscle group raw value"),
            "soreness": prop("integer", "Reported soreness, 1 to 4"),
            "pump": prop("integer", "Reported pump, 1 to 4"),
            "jointPain": prop("integer", "Reported joint discomfort, 1 to 4"),
            "workload": prop("integer", "Reported workload, 1 to 4"),
        ]),
        "required": .array(["muscleGroup", "soreness", "pump", "jointPain", "workload"]
            .map(BYOKJSONValue.string)),
    ])

    static let mesocycleTools = [
        tool(
            "get_mesocycle",
            "Read the current training block, weekly targets, and next training day.",
            props: [:]
        ),
        tool(
            "update_mesocycle",
            "Start a training block, advance after a completed day or week, or clear the current block.",
            props: [
                "action": prop("string", "start, complete_day, complete_week, or clear"),
                "template": prop(
                    "string",
                    "fullBody3x, upperLower4x, upperLowerArms5x, pushPullLegs6x, adhdMVS3x"
                ),
                "weeks": prop("integer", "Total weeks (4 to 8, including deload)"),
                "name": prop("string", "Optional block name"),
                "feedback": .object([
                    "type": .string("array"),
                    "description": .string("Optional user-reported muscle ratings at week completion."),
                    "items": mesocycleFeedbackItem,
                ]),

            ],
            required: ["action"]
        ),
    ]
}

extension BioCoachAppToolExecutor {
    private struct MesocycleUndo: Codable {
        let before: MesocyclePlan?
        let after: MesocyclePlan?
    }

    func executeMesocycle(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        guard ["get_mesocycle", "update_mesocycle"].contains(call.name) else { return nil }
        do {
            let previous = try await mesocycleRepository.load()
            if call.name == "get_mesocycle" {
                return try BYOKToolExecutionOutcome(
                    output: encodeMesocycle(previous),
                    actionRecord: CoachToolActionRecord(
                        toolName: call.name, title: "Read training block", detail: previous?.name ?? ""
                    )
                )
            }
            let next = try changedMesocycle(previous, call: call)
            let output = try encodeMesocycle(next)
            try await mesocycleRepository.save(next)
            return BYOKToolExecutionOutcome(
                output: output,
                actionRecord: CoachToolActionRecord(
                    toolName: call.name,
                    title: "Updated training block",
                    detail: next?.name ?? "",
                    isMutation: true,
                    undoPayload: encodeUndoPayload(
                        prefix: "restore_mesocycle",
                        value: MesocycleUndo(before: previous, after: next)
                    )
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Check the training block, action, and template.")
        }
    }

    private func changedMesocycle(_ plan: MesocyclePlan?, call: BYOKToolCall) throws -> MesocyclePlan? {
        switch call.arguments["action"]?.stringValue {
        case "start":
            guard
                let raw = call.arguments["template"]?.stringValue,
                let template = MesocycleSplitTemplate(rawValue: raw)
            else { throw MesocycleToolError.invalidAction }
            return MesocycleEngine.buildPlan(
                template: template,
                totalWeeks: call.arguments["weeks"]?.intValue ?? 5,
                name: call.arguments["name"]?.stringValue,
                createdAt: health.now()
            )
        case "clear":
            return nil
        case "complete_day":
            guard let plan, !plan.isCompleted else { throw MesocycleToolError.invalidAction }
            return MesocycleEngine.advanceDay(in: plan)
        case "complete_week":
            guard let plan, !plan.isCompleted else { throw MesocycleToolError.invalidAction }
            return try completeMesocycleWeek(plan, feedback: call.arguments["feedback"])
        default:
            throw MesocycleToolError.invalidAction
        }
    }

    private func completeMesocycleWeek(
        _ plan: MesocyclePlan,
        feedback: BYOKJSONValue?
    ) throws -> MesocyclePlan {
        let ratings: [MuscleBiofeedback]
        if let feedback {
            let encoded = try JSONEncoder().encode(feedback)
            ratings = try JSONDecoder().decode([MuscleBiofeedback].self, from: encoded)
            guard
                Set(ratings.map(\.muscleGroup)).count == ratings.count,
                ratings.allSatisfy({ entry in
                    [entry.soreness, entry.pump, entry.jointPain, entry.workload]
                        .allSatisfy { (1 ... 4).contains($0) }
                })
            else { throw MesocycleToolError.invalidAction }
        } else {
            ratings = []
        }
        let sets = plan.days.flatMap(\.slots).reduce(into: [MuscleGroup: Double]()) { totals, slot in
            totals[slot.primaryMuscle, default: 0] += Double(slot.targetSets)
        }
        let adjustments = MesocycleAutoregulationEngine.evaluate(feedback: ratings, weeklySetsByMuscle: sets)
        return MesocycleEngine.advanceWeek(
            plan: plan,
            adjustments: adjustments,
            triggerEarlyDeload: MesocycleAutoregulationEngine
                .shouldTriggerEarlyDeload(adjustments: adjustments)
        )
    }

    private func encodeMesocycle(_ plan: MesocyclePlan?) throws -> BYOKJSONValue {
        guard let plan else { return .object(["plan": .null]) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try .object([
            "plan": JSONDecoder().decode(BYOKJSONValue.self, from: encoder.encode(plan)),
            "deload_week": .bool(plan.isDeloadWeek),
            "week_target_rir": .number(Double(plan.targetRIR)),
        ])
    }

    func undoMesocycle(_ payload: String) async -> Bool {
        guard let undo: MesocycleUndo = decodeUndoPayload(base64: payload) else { return false }
        do {
            guard try await mesocycleRepository.load() == undo.after else { return false }
            try await mesocycleRepository.save(undo.before)
            return true
        } catch { return false }
    }

    private enum MesocycleToolError: Error { case invalidAction }
}
