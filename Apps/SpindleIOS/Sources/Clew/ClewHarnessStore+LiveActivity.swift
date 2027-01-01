import Foundation
import SpindleClew
import SpindleDomain

struct ClewLiveActivityStep: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let detail: String?
    var isCompleted: Bool
    var isRetry: Bool = false
}

extension ClewHarnessStore {
    func recordLiveEvent(_ event: BYOKTurnEvent, from provider: BYOKPlatform) {
        switch event {
        case .thinking:
            acceptsSteering = true
            draftResponse = ""
            reasoningSummary = ""
            if liveActivitySteps.isEmpty {
                liveActivitySteps.append(
                    ClewLiveActivityStep(title: "Thinking", detail: nil, isCompleted: false)
                )
            }
        case let .retrying(attempt):
            startRetryStep(attempt: attempt)
        case let .switchedModel(model):
            startLiveStep(title: "Switching Gemini model", detail: model)
        case let .cacheUsage(model, promptTokens, cachedTokens):
            // The user may have changed provider while this reply was running.
            lastCacheUsage = provider != platform ? nil
                : "\(model) · \(cachedTokens) of \(promptTokens) prompt tokens cached"
        case let .callingTool(name):
            startToolStep(name)
        case let .toolCompleted(record):
            finishToolStep(record)
        case let .textDelta(text):
            draftResponse += text
        case let .reasoningSummaryDelta(text):
            reasoningSummary += text
        case .replying:
            acceptsSteering = false
            startLiveStep(title: "Writing reply")
        }
    }

    private func startToolStep(_ name: String) {
        let readable = name.replacingOccurrences(of: "_", with: " ").capitalized
        for index in liveActivitySteps.indices where liveActivitySteps[index].detail != "Running..." {
            liveActivitySteps[index].isCompleted = true
        }
        liveActivitySteps.append(ClewLiveActivityStep(
            title: readable,
            detail: "Running...",
            isCompleted: false
        ))
    }

    private func finishToolStep(_ record: ClewToolActionRecord) {
        let called = record.toolName.replacingOccurrences(of: "_", with: " ").capitalized
        if
            let last = liveActivitySteps
                .firstIndex(where: { $0.title == called && $0.detail == "Running..." })
        {
            liveActivitySteps[last] = ClewLiveActivityStep(
                title: record.title,
                detail: record.detail,
                isCompleted: true
            )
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
        liveActivitySteps.append(ClewLiveActivityStep(
            title: title, detail: detail, isCompleted: false, isRetry: isRetry
        ))
    }

    private func markPendingStepsComplete() {
        for idx in liveActivitySteps.indices {
            liveActivitySteps[idx].isCompleted = true
        }
    }
}
