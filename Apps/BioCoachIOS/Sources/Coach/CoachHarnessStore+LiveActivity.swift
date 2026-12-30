import BioCoachCoach
import Foundation

struct CoachLiveActivityStep: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let detail: String?
    var isCompleted: Bool
    var isRetry: Bool = false
}

extension CoachHarnessStore {
    func recordLiveEvent(_ event: BYOKTurnEvent) {
        switch event {
        case .thinking:
            acceptsSteering = true
            draftResponse = ""
            if liveActivitySteps.isEmpty {
                liveActivitySteps.append(
                    CoachLiveActivityStep(title: "Thinking", detail: nil, isCompleted: false)
                )
            }
        case let .retrying(attempt):
            startRetryStep(attempt: attempt)
        case let .switchedModel(model):
            startLiveStep(title: "Switching Gemini model", detail: model)
        case let .cacheUsage(model, promptTokens, cachedTokens):
            lastGeminiCacheUsage = "\(model) · \(cachedTokens) of \(promptTokens) prompt tokens cached"
        case let .callingTool(name):
            let readable = name.replacingOccurrences(of: "_", with: " ").capitalized
            startLiveStep(title: readable, detail: "Running...")
        case let .toolCompleted(record):
            if let last = liveActivitySteps.indices.last {
                liveActivitySteps[last] = CoachLiveActivityStep(
                    title: record.title,
                    detail: record.detail,
                    isCompleted: true
                )
            }
        case let .textDelta(text):
            draftResponse += text
        case .replying:
            acceptsSteering = false
            startLiveStep(title: "Writing reply")
        }
    }

    private func startRetryStep(attempt: Int) {
        if let last = liveActivitySteps.last, last.isRetry, !last.isCompleted {
            liveActivitySteps.removeLast()
        }
        startLiveStep(title: "Retrying connection", detail: "Attempt \(attempt)", isRetry: true)
    }

    private func startLiveStep(title: String, detail: String? = nil, isRetry: Bool = false) {
        markPendingStepsComplete()
        liveActivitySteps.append(CoachLiveActivityStep(
            title: title, detail: detail, isCompleted: false, isRetry: isRetry
        ))
    }

    private func markPendingStepsComplete() {
        for idx in liveActivitySteps.indices {
            liveActivitySteps[idx].isCompleted = true
        }
    }
}
