import BioCoachCoach

#if canImport(FoundationModels)
    import FoundationModels
#endif

struct AppleExplanationModel: OnDeviceExplanationModel {
    var isAvailable: Bool {
        #if canImport(FoundationModels)
            if #available(iOS 26, *) {
                return SystemLanguageModel.default.isAvailable
            }
        #endif
        return false
    }

    func explain(_ action: String) async throws -> String {
        #if canImport(FoundationModels)
            if #available(iOS 26, *) {
                let session = LanguageModelSession(
                    instructions: """
                    In one plain sentence, explain why this action may be helpful.
                    Preserve the intent. Do not add actions, claims, or medical advice.
                    """
                )
                return try await session.respond(to: action).content
            }
        #endif
        throw ModelError.unavailable
    }

    private enum ModelError: Error {
        case unavailable
    }
}
