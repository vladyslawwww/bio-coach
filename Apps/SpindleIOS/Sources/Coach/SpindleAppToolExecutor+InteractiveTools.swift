import Foundation
import SpindleCoach
import SpindleDomain

extension SpindleToolCatalog {
    static let coachingTools = [
        tool(
            "ask_user",
            "Ask one question when you need missing information. Call it by itself and wait for the user.",
            props: [
                "question": prop("string", "The question to display to the user"),
                "options": .object(["type": .string("array"), "items": .object(["type": .string("string")])]),
            ],
            required: ["question"]
        ),
        tool(
            "calculate",
            "Arithmetic. percent_change uses a as the positive baseline and b as the new value.",
            props: [
                "operation": prop("string", "add, subtract, multiply, divide, percent_change"),
                "a": prop("number", "First operand"),
                "b": prop("number", "Second operand"),
            ],
            required: ["operation", "a", "b"]
        ),
        tool(
            "summarize_numbers",
            "Summarize up to 1000 values. Percentage change uses the first value as a positive baseline.",
            props: ["values": .object([
                "type": .string("array"),
                "items": .object(["type": .string("number")]),
            ])],
            required: ["values"]
        ),
        tool(
            "web_search",
            "Search Exa, Wikipedia, or Europe PMC. Public topics only.",
            props: [
                "studies": prop("boolean", "True for scientific papers, false for Wikipedia and images"),
                "query": prop(
                    "string",
                    "Public topic, up to 120 characters. Never send personal data."
                ),
            ],
            required: ["query"]
        ),
        tool(
            "verify_demo",
            "Check a known YouTube video's title and channel before attaching it to a routine.",
            props: [
                "exercise": prop("string", "Exact exercise name"),
                "url": prop("string", "YouTube video URL"),
                "channel": prop("string", "Expected channel name"),
            ],
            required: ["exercise", "url", "channel"]
        ),
        tool(
            "schedule_check_in",
            "Request one local reminder. Automatic review on Coach open needs opt-in.",
            props: [
                "at": prop("string", "Future ISO 8601 timestamp with timezone, within 30 days"),
                "about": prop(
                    "string",
                    "What to look at together, in a few words. Shown on the Lock Screen, so no health values"
                ),
            ],
            required: ["at", "about"]
        ),
    ]
}

extension SpindleAppToolExecutor {
    func calculate(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        guard
            let operation = call.arguments["operation"]?.stringValue,
            let lhs = call.arguments["a"]?.doubleValue, let rhs = call.arguments["b"]?.doubleValue,
            let value = CoachCalculation.evaluate(operation, lhs, rhs)
        else {
            return errorOutcome(tool: call.name, message: "Invalid operation or undefined result")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["result": .number(value)]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Calculated \(operation)",
                detail: "\(lhs), \(rhs) → \(value)"
            )
        )
    }

    func summarizeNumbers(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        guard let items = call.arguments["values"]?.arrayValue else {
            return errorOutcome(tool: call.name, message: "Provide an array of numbers.")
        }
        let values = items.compactMap(\.doubleValue)
        guard values.count == items.count, let summary = CoachCalculation.summarize(values) else {
            return errorOutcome(tool: call.name, message: "Provide between 1 and 1000 finite numbers.")
        }
        return BYOKToolExecutionOutcome(
            output: .object(summary.mapValues(BYOKJSONValue.number)),
            actionRecord: CoachToolActionRecord(
                toolName: call.name, title: "Summarized numbers", detail: "\(values.count) values"
            )
        )
    }
}
