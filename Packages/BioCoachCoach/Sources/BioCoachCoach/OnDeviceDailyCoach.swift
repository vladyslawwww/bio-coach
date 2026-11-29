public protocol OnDeviceExplanationModel: Sendable {
    var isAvailable: Bool { get }
    func explain(_ action: String) async throws -> String
}

public struct OnDeviceDailyCoach: Sendable {
    private let model: any OnDeviceExplanationModel

    public init(model: any OnDeviceExplanationModel) {
        self.model = model
    }

    public func explanation(for brief: CoachingBriefResponse) async -> String? {
        guard model.isAvailable else { return nil }
        do {
            return try await model.explain(brief.oneNextAction)
        } catch {
            return nil
        }
    }
}
