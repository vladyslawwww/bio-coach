import Foundation

extension BYOKProviderDiagnostics {
    static func parseModels(root: BYOKJSONValue, platform: BYOKPlatform) -> [BYOKModelDescriptor] {
        switch platform {
        case .gemini:
            parseGeminiModels(root)
        case .openAI:
            parseOpenAIModels(root)
        case .anthropic:
            parseAnthropicModels(root)
        }
    }

    static func isFreeTierFriendly(modelID: String, platform: BYOKPlatform) -> Bool {
        guard platform == .gemini else { return false }
        let lower = modelID.lowercased()
        let freeTokens = ["flash-lite", "flash", "helium", "hydrogen"]
        let paidOnly = ["neon", "carbon", "pro-preview"]
        return freeTokens.contains(where: { lower.contains($0) })
            && !paidOnly.contains(where: { lower.contains($0) })
    }

    private static func parseGeminiModels(_ root: BYOKJSONValue) -> [BYOKModelDescriptor] {
        let entries = root.objectValue?["models"]?.arrayValue ?? []
        var descriptors: [BYOKModelDescriptor] = []
        for entry in entries {
            guard let obj = entry.objectValue, let rawName = obj["name"]?.stringValue else { continue }
            let methods = obj["supportedGenerationMethods"]?.arrayValue?.compactMap(\.stringValue) ?? []
            guard methods.contains("generateContent") else { continue }
            let id = rawName.hasPrefix("models/") ? String(rawName.dropFirst(7)) : rawName
            guard !id.contains("embedding"), !id.contains("aqa"), !id.contains("imagen") else { continue }
            let display = obj["displayName"]?.stringValue ?? id
            let free = isFreeTierFriendly(modelID: id, platform: .gemini)
            descriptors.append(BYOKModelDescriptor(id: id, displayName: display, isFreeTierFriendly: free))
        }
        return sortGeminiModels(descriptors)
    }

    private static func parseOpenAIModels(_ root: BYOKJSONValue) -> [BYOKModelDescriptor] {
        let entries = root.objectValue?["data"]?.arrayValue ?? []
        let prefixes = ["gpt-6", "gpt-5", "gpt-4.1", "gpt-4o", "o4", "o3", "o1"]
        let blocked = ["audio", "realtime", "transcribe", "tts", "image", "moderation", "embedding"]
        var ids: [String] = []
        for entry in entries {
            guard let id = entry.objectValue?["id"]?.stringValue else { continue }
            let lower = id.lowercased()
            guard
                prefixes.contains(where: { lower.hasPrefix($0) }),
                !blocked.contains(where: { lower.contains($0) })
            else { continue }
            ids.append(id)
        }
        return ids.sorted(by: >).prefix(25).map { BYOKModelDescriptor(id: $0) }
    }

    private static func parseAnthropicModels(_ root: BYOKJSONValue) -> [BYOKModelDescriptor] {
        let entries = root.objectValue?["data"]?.arrayValue ?? []
        return entries.compactMap { entry in
            guard let obj = entry.objectValue, let id = obj["id"]?.stringValue else { return nil }
            let display = obj["display_name"]?.stringValue ?? id
            return BYOKModelDescriptor(id: id, displayName: display)
        }
    }

    private static func sortGeminiModels(_ models: [BYOKModelDescriptor]) -> [BYOKModelDescriptor] {
        let priority = BYOKHarnessConfig.suggestedModels(for: .gemini)
        return models.sorted { lhs, rhs in
            let leftRank = priority.firstIndex(of: lhs.id) ?? Int.max
            let rightRank = priority.firstIndex(of: rhs.id) ?? Int.max
            if leftRank != rightRank {
                return leftRank < rightRank
            }
            if lhs.isFreeTierFriendly != rhs.isFreeTierFriendly {
                return lhs.isFreeTierFriendly
            }
            return lhs.id > rhs.id
        }
    }
}
