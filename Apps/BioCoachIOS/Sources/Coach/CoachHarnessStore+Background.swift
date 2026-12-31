import SwiftUI

extension CoachHarnessStore {
    func beginRun(threadID: UUID, executor: BioCoachAppToolExecutor) {
        executor.verifiedVideos = [:]
        executor.researchImages = [:]
        isThinking = true
        activeTurnThreadID = threadID
        liveActivitySteps = []
    }

    func endRun() {
        acceptsSteering = false
        isThinking = false
        activeTurnThreadID = nil
        liveActivitySteps = []
        draftResponse = ""
        reasoningSummary = ""
    }

    func executeResumableTurn(_ request: TurnRequest, executor: BioCoachAppToolExecutor) async {
        let task = Task { await executeTurn(request, executor: executor) }
        activeRunTask = task
        let lease = UIApplication.shared.beginBackgroundTask(withName: "Coach reply") {
            task.cancel()
        }
        defer {
            activeRunTask = nil
            if lease != .invalid {
                UIApplication.shared.endBackgroundTask(lease)
            }
        }
        await task.value
    }
}
