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

    static func geminiFallbackModel(from available: [String], excluding selected: String) -> String? {
        // Google lists standard input and output on the free tier for these exact IDs.
        let freeModels = [
            "gemini-3.5-flash-lite",
            "gemini-3.1-flash-lite",
            "gemini-3.8-flash",
            "gemini-helium",
        ]
        return freeModels.first { $0 != selected && available.contains($0) }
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
        let nonChatModels = [
            "embedding",
            "aqa",
            "imagen",
            "-tts",
            "nano-banana",
            "-image",
            "lyria",
            "veo",
            "-live",
        ]
        var descriptors: [BYOKModelDescriptor] = []
        for entry in entries {
            guard let obj = entry.objectValue, let rawName = obj["name"]?.stringValue else { continue }
            let methods = obj["supportedGenerationMethods"]?.arrayValue?.compactMap(\.stringValue) ?? []
            guard methods.contains("generateContent") else { continue }
            let id = rawName.hasPrefix("models/") ? String(rawName.dropFirst(7)) : rawName
            let lower = id.lowercased()
            guard !id.isEmpty, !nonChatModels.contains(where: { lower.contains($0) }) else { continue }
            let display = obj["displayName"]?.stringValue ?? id
            let free = isFreeTierFriendly(modelID: id, platform: .gemini)
            descriptors.append(BYOKModelDescriptor(id: id, displayName: display, isFreeTierFriendly: free))
        }
        return descriptors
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
        return ids.sorted(by: >).map { BYOKModelDescriptor(id: $0) }
    }

    private static func parseAnthropicModels(_ root: BYOKJSONValue) -> [BYOKModelDescriptor] {
        let entries = root.objectValue?["data"]?.arrayValue ?? []
        return entries.compactMap { entry in
            guard let obj = entry.objectValue, let id = obj["id"]?.stringValue else { return nil }
            let display = obj["display_name"]?.stringValue ?? id
            return BYOKModelDescriptor(id: id, displayName: display)
        }
    }

    static func sortGeminiModels(_ models: [BYOKModelDescriptor]) -> [BYOKModelDescriptor] {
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
