import Foundation
import SpindleCoach
import SpindleDomain

extension SpindleToolCatalog {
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
            "Start a training block, advance after a completed day or week, swap one exercise, "
                + "or clear the current block.",
            props: [
                "action": prop("string", "start, complete_day, complete_week, swap_exercise, or clear"),
                "template": prop(
                    "string",
                    "fullBody3x, upperLower4x, upperLowerArms5x, pushPullLegs6x, adhdMVS3x"
                ),
                "weeks": prop("integer", "Total weeks (4 to 8, including deload)"),
                "name": prop("string", "Optional block name"),
                "day": prop("integer", "For swap_exercise: day number in the block, which is dayIndex + 1"),
                "exercise": prop("string", "For swap_exercise: the planned exercise to replace"),
                "replacement": prop("string", "For swap_exercise: the catalog exercise to do instead"),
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

extension SpindleAppToolExecutor {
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
            return errorOutcome(
                tool: call.name,
                message: "Check the training block, action, template, day, and exercise names."
            )
        }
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
}
