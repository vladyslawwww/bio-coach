import SwiftUI
#if canImport(FoundationModels)
    import FoundationModels
#endif

extension DailyCoachView {
    func requestExplanation() async {
        defer { isGenerating = false }
        modelStatus = nil
        #if canImport(FoundationModels)
            if #available(iOS 26, *), await explainUsingFoundationModels() {
                return
            }
        #endif
        modelStatus = "On-device explanations need Apple Intelligence. Your next action is above."
    }

    #if canImport(FoundationModels)
        @available(iOS 26, *)
        @available(iOS 26, *)
        func explainUsingFoundationModels() async -> Bool {
            switch SystemLanguageModel.default.availability {
            case .available:
                await explainOnDevice()
            case let .unavailable(reason):
                modelStatus = reason.bioCoachStatusMessage
            }
            return true
        }
    #endif
}
