import BioCoachDomain
import Foundation

extension CalendarPlanViewModel {
    func scheduleGymRecommendation() async {
        guard let block = dayPlan?.gymRecommendation.block else { return }
        guard !isRefreshingPlan, syncState.phase == .ready, block.startDate >= now() else {
            feedbackMessage = "Refresh calendars before saving a plan."
            return
        }
        await persistBlock(block, successText: "Saved \(label(for: block.activityKind)) locally.")
    }

    func scheduleWalkRecommendation() async {
        guard let block = dayPlan?.walkRecommendation.block else { return }
        guard !isRefreshingPlan, syncState.phase == .ready, block.startDate >= now() else {
            feedbackMessage = "Refresh calendars before saving a plan."
            return
        }
        await persistBlock(block, successText: "Saved \(label(for: block.activityKind)) locally.")
    }

    func scheduleManualPlan() async {
        guard !isRefreshingPlan else {
            feedbackMessage = "Refresh calendars before saving a plan."
            return
        }
        refreshActiveRequest()
        let start = planner.resolveLocalTime(
            hour: manualStartHour,
            minute: 0,
            on: baseRequest.targetDate,
            timeZoneIdentifier: baseRequest.timeZoneIdentifier
        )
        let end = start.addingTimeInterval(Double(effectiveManualDurationMinutes) * 60.0)
        guard start >= now(), end > start else {
            feedbackMessage = "Choose a future time for the manual plan."
            return
        }
        await runRepositoryOperation {
            let block = try PlannedActivityBlock(
                activityKind: manualActivityKind,
                startDate: start,
                endDate: end,
                createdAt: baseRequest.targetDate
            )
            try await saveAndRefresh(
                block,
                successText: "Manual \(label(for: block.activityKind)) saved locally."
            )
        }
    }

    func deleteBlock(id: UUID) async {
        await runRepositoryOperation {
            let removed = try await repository.delete(id: id)
            lastAction = .deleted(removed)
            feedbackMessage = "Removed \(label(for: removed.activityKind)). Tap Restore to undo."
            try await refreshBlocksAndPlan()
        }
    }

    func undoLastAction() async {
        guard let action = lastAction else { return }
        await runRepositoryOperation {
            try await applyUndo(action)
            lastAction = nil
            try await refreshBlocksAndPlan()
        }
    }

    func loadSavedBlocks() async {
        await runRepositoryOperation {
            savedBlocks = try await repository.fetchAll()
        }
    }

    func recomputePlan() {
        let activeBusy = syncState.phase == .ready ? syncState.busyWindows : []
        dayPlan = planner.planDay(
            request: baseRequest,
            busyWindows: activeBusy,
            existingBlocks: savedBlocks,
            cutoffDate: now()
        )
    }

    private func persistBlock(_ block: PlannedActivityBlock, successText: String) async {
        await runRepositoryOperation {
            try await saveAndRefresh(block, successText: successText)
        }
    }

    private func saveAndRefresh(_ block: PlannedActivityBlock, successText: String) async throws {
        try await repository.save(block)
        lastAction = .saved(block)
        feedbackMessage = successText
        try await refreshBlocksAndPlan()
    }

    private func refreshBlocksAndPlan() async throws {
        savedBlocks = try await repository.fetchAll()
        recomputePlan()
    }

    private func applyUndo(_ action: ReversiblePlanAction) async throws {
        switch action {
        case let .saved(block):
            _ = try await repository.delete(id: block.id)
            feedbackMessage = "Cancelled planned \(label(for: block.activityKind))."
        case let .deleted(block):
            try await repository.restore(block)
            feedbackMessage = "Restored \(label(for: block.activityKind))."
        }
    }

    private func runRepositoryOperation(_ work: () async throws -> Void) async {
        do {
            try await work()
        } catch {
            feedbackMessage = error.localizedDescription
        }
    }
}
