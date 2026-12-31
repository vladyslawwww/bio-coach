import Foundation

extension BYOKHarnessWireCodec {
    static func geminiThinkingConfig(
        model: String,
        effort: BYOKReasoningEffort
    ) -> BYOKJSONValue? {
        let summaries: [String: BYOKJSONValue] = ["includeThoughts": .bool(true)]
        let name = model.lowercased()
        let thinkingFamilies = ["gemini-2.5", "gemini-3", "gemini-4", "gemini-helium"]
        guard thinkingFamilies.contains(where: name.hasPrefix) else { return nil }
        guard effort != .auto else { return .object(summaries) }
        if name.hasPrefix("gemini-2.5") {
            return .object(summaries
                .merging(["thinkingBudget": .number(geminiThinkingBudget(effort))]) { _, new in new })
        }
        let level = switch effort {
        case .low: "LOW"
        case .medium: "MEDIUM"
        case .high: "HIGH"
        case .auto: "LOW"
        }
        return .object(summaries.merging(["thinkingLevel": .string(level)]) { _, new in new })
    }

    private static func geminiThinkingBudget(_ effort: BYOKReasoningEffort) -> Double {
        switch effort {
        case .low: 1024
        case .medium: 4096
        case .high: 8192
        case .auto: 0
        }
    }

    static func geminiFunctionDeclaration(_ tool: BYOKToolDefinition) -> BYOKJSONValue {
        var declaration: [String: BYOKJSONValue] = [
            "name": .string(tool.name),
            "description": .string(tool.description),
        ]
        if let parameters = geminiSchema(tool.parameters, omitIfEmptyObject: true) {
            declaration["parameters"] = parameters
        }
        return .object(declaration)
    }

    private static func geminiSchema(
        _ value: BYOKJSONValue,
        omitIfEmptyObject: Bool = false
    ) -> BYOKJSONValue? {
        guard var object = value.objectValue else { return value }
        object.removeValue(forKey: "additionalProperties")
        object.removeValue(forKey: "$schema")
        normalizeNullableType(&object)

        guard normalizeObjectProperties(&object, omitIfEmptyObject: omitIfEmptyObject) else {
            return nil
        }
        if let items = object["items"], let convertedItems = geminiSchema(items) {
            object["items"] = convertedItems
        }
        return .object(object)
    }

    private static func normalizeObjectProperties(
        _ object: inout [String: BYOKJSONValue],
        omitIfEmptyObject: Bool
    ) -> Bool {
        let isObject = object["type"]?.stringValue?.lowercased() == "object"
        guard let props = object["properties"]?.objectValue else {
            return !(omitIfEmptyObject && isObject)
        }
        if props.isEmpty {
            if omitIfEmptyObject, isObject {
                return false
            }
            object.removeValue(forKey: "properties")
            return true
        }
        var normalized: [String: BYOKJSONValue] = [:]
        for (key, propValue) in props {
            if let converted = geminiSchema(propValue) {
                normalized[key] = converted
            }
        }
        object["properties"] = .object(normalized)
        return true
    }

    private static func normalizeNullableType(_ object: inout [String: BYOKJSONValue]) {
        guard let typeArray = object["type"]?.arrayValue else { return }
        let names = typeArray.compactMap(\.stringValue)
        if let primary = names.first(where: { $0.lowercased() != "null" }) {
            object["type"] = .string(primary)
        }
        if names.contains(where: { $0.lowercased() == "null" }) {
            object["nullable"] = .bool(true)
        }
    }
}
