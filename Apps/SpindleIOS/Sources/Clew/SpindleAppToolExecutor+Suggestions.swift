import Foundation
import SpindleClew
import SpindleDomain

extension SpindleToolCatalog {
    static let suggestionTools = [
        tool(
            "get_suggestions",
            "Read changes that fit the user's goals and last four weeks, and the ones already in use. "
                + "Each comes from fixed rules and says its numbers.",
            props: [:]
        ),
        tool(
            "answer_suggestion",
            "Try, refuse or undo one suggestion, after the user said so.",
            props: [
                "id": prop("string", "The id from get_suggestions"),
                "answer": prop("string", "try, refuse or undo"),
            ],
            required: ["id", "answer"]
        ),
    ]
}

extension SpindleAppToolExecutor {
    func executeSuggestionTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "get_suggestions": await readSuggestions(call)
        case "answer_suggestion": await answerSuggestion(call)
        default: nil
        }
    }

    private func readSuggestions(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        await suggestions.refresh(routineInput(at: health.now()))
        if let status = suggestions.status {
            return errorOutcome(tool: call.name, message: status)
        }
        return BYOKToolExecutionOutcome(
            output: .object(suggestionsJSON()),
            actionRecord: ClewToolActionRecord(
                toolName: call.name, title: "Read suggestions", detail: "\(suggestions.open.count) open"
            )
        )
    }

    private func answerSuggestion(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        await suggestions.refresh(routineInput(at: health.now()))
        let id = call.arguments["id"]?.stringValue
        let answer = call.arguments["answer"]?.stringValue
        let choices = answer == "undo" ? suggestions.inUse : suggestions.open
        guard let chosen = choices.first(where: { $0.id == id }) else {
            return errorOutcome(tool: call.name, message: "No such suggestion. Read get_suggestions first.")
        }
        let title: String
        let saved: Bool
        switch answer {
        case "try": (title, saved) = await ("Tried a suggestion", suggestions.start(chosen))
        case "refuse": (title, saved) = await ("Refused a suggestion", suggestions.refuse(chosen))
        case "undo": (title, saved) = await ("Undid a suggestion", suggestions.undo([chosen]))
        default: return errorOutcome(tool: call.name, message: "answer must be try, refuse or undo.")
        }
        guard saved else {
            return errorOutcome(tool: call.name, message: suggestions.status ?? "Could not save that.")
        }
        onDataChanged()
        return BYOKToolExecutionOutcome(
            output: .object(suggestionsJSON()),
            actionRecord: ClewToolActionRecord(
                toolName: call.name,
                title: title,
                detail: chosen.title,
                isMutation: true,
                undoPayload: answer == "try" ? "undo_suggestion:\(chosen.id)" : nil
            )
        )
    }

    func undoSuggestion(_ id: String) async -> Bool {
        guard let chosen = suggestions.inUse.first(where: { $0.id == id }) else { return false }
        return await suggestions.undo([chosen])
    }

    private func suggestionsJSON() -> [String: BYOKJSONValue] {
        func list(_ suggestions: [Suggestion]) -> BYOKJSONValue {
            .array(suggestions.map { suggestion in
                .object([
                    "id": .string(suggestion.id), "change": .string(suggestion.title),
                    "reason": .string(suggestion.reason), "pillar": .string(suggestion.pillar.rawValue),
                ])
            })
        }
        return ["open": list(suggestions.open), "in_use": list(suggestions.inUse)]
    }
}
