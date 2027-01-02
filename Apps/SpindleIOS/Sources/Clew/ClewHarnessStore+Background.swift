import SwiftUI

extension ClewHarnessStore {
    func beginRun(threadID: UUID, executor: SpindleAppToolExecutor) {
        executor.verifiedVideos = [:]
        executor.researchImages = [:]
        executor.foundFoods = [:]
        executor.deletedFoods = []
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

    func executeResumableTurn(_ request: TurnRequest, executor: SpindleAppToolExecutor) async {
        let task = Task { await executeTurn(request, executor: executor) }
        activeRunTask = task
        let lease = UIApplication.shared.beginBackgroundTask(withName: "Clew reply") {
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
