import BioCoachCoach
import SwiftUI

@MainActor
@Observable
final class DailyCoachStore {
    private(set) var generatedExplanation: String?
    private(set) var modelStatus: String?
    private(set) var isExplaining = false

    let brief: CoachingBriefResponse
    private let onDeviceCoach: OnDeviceDailyCoach

    init(brief: CoachingBriefResponse, model: any OnDeviceExplanationModel = AppleExplanationModel()) {
        self.brief = brief
        onDeviceCoach = OnDeviceDailyCoach(model: model)
    }

    func explainOnDevice() async {
        guard !isExplaining else { return }
        isExplaining = true
        defer { isExplaining = false }
        modelStatus = nil
        generatedExplanation = await onDeviceCoach.explanation(for: brief)
        if generatedExplanation == nil {
            modelStatus = "On-device explanation unavailable. Your local action is above."
        }
    }
}
