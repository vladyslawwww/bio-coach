import Foundation
import SpindleCoach
import SpindleDomain

extension SpindleAppToolExecutor {
    private struct GymUndo: Codable {
        let expected: TrainingVenuePreferences
        let previous: TrainingVenuePreferences
    }

    func executeGymTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        let previous = trainingStore.state.venuePreferences
        var next = previous
        let args = call.arguments
        let id: String?
        switch call.name {
        case "get_gym_profiles":
            var visible = previous
            for index in visible.venues.indices {
                visible.venues[index].machines = visible.venues[index].machines?.map {
                    var machine = $0
                    machine.photoData = nil
                    return machine
                }
            }
            return gymResult(call, value: visible, title: "Read gym profiles", adding: ["cost": gymCost])
        case "get_gym_substitutions":
            return gymSubstitutions(call, preferences: previous)
        case "save_gym_profile": id = saveGym(args, in: &next)
        case "save_gym_machine": id = saveGymMachine(args, in: &next)
        case "save_gym_exercise": id = saveGymExercise(args, in: &next)
        case "delete_gym_record": id = deleteGymRecord(args, in: &next)
        default: return nil
        }
        guard let id else { return errorOutcome(tool: call.name, message: "Invalid gym record fields.") }
        guard await trainingStore.coordinator.updateVenuePreferences(next) else {
            return errorOutcome(tool: call.name, message: "Gym changes could not be saved.")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "id": .string(id)]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Updated training inventory",
                detail: id,
                isMutation: true,
                undoPayload: encodeUndoPayload(
                    prefix: "restore_gym_profiles",
                    value: GymUndo(expected: next, previous: previous)
                )
            )
        )
    }

    func undoGymEdit(_ payload: String) async -> Bool {
        guard
            let undo: GymUndo = decodeUndoPayload(base64: payload),
            trainingStore.state.venuePreferences == undo.expected
        else { return false }
        return await trainingStore.coordinator.updateVenuePreferences(undo.previous)
    }

    func gymText(_ value: BYOKJSONValue?) -> String? {
        let text = value?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (1 ... 300).contains(text.count) ? text : nil
    }

    func gymList(_ value: BYOKJSONValue?) -> [String]? {
        guard let value else { return [] }
        guard let elements = value.arrayValue, elements.count <= 100 else { return nil }
        let strings = elements.compactMap(gymText)
        return strings.count == elements.count ? strings : nil
    }

    func gymResult(
        _ call: BYOKToolCall,
        value: some Encodable,
        title: String,
        adding extra: [String: BYOKJSONValue] = [:]
    ) -> BYOKToolExecutionOutcome {
        do {
            let encoded = try JSONEncoder().encode(value)
            let fields = try JSONDecoder().decode([String: BYOKJSONValue].self, from: encoded)
            return BYOKToolExecutionOutcome(
                output: .object(fields.merging(extra) { field, _ in field }),
                actionRecord: CoachToolActionRecord(toolName: call.name, title: title, detail: "")
            )
        } catch { return errorOutcome(tool: call.name, message: "Could not read gym inventory.") }
    }
}
