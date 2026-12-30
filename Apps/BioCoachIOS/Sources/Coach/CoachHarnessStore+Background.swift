import SwiftUI

extension CoachHarnessStore {
    func beginRun(threadID: UUID, executor: BioCoachAppToolExecutor) {
        executor.verifiedVideos = [:]
        executor.researchImages = [:]
        executor.readExternalContent = false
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
    }

    func executeResumableTurn(_ request: TurnRequest, executor: BioCoachAppToolExecutor) async {
        let task = Task { await executeTurn(request, executor: executor) }
        activeRunTask = task
        let lease = UIApplication.shared.beginBackgroundTask(withName: "Coach reply") { [weak self] in
            task.cancel()
            Task { @MainActor in self?.resolveApproval(false) }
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
