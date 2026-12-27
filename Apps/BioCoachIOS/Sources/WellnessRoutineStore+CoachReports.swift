import BioCoachDomain
import BioCoachPersistence
import Foundation

extension WellnessRoutineStore {
    func logCoachReport(
        messageID: UUID,
        waterBottleCount: Int,
        customWaterAmountMillilitres: Int?,
        supplementScheduleID: UUID?,
        at date: Date
    ) async -> CoachWellnessLogResult? {
        guard !isUpdatingCoachReport else { return nil }
        isUpdatingCoachReport = true
        defer { isUpdatingCoachReport = false }
        do {
            let result = try await repository.logCoachReportedIntake(
                messageID: messageID,
                waterBottleCount: waterBottleCount,
                customWaterAmountMillilitres: customWaterAmountMillilitres,
                supplementScheduleID: supplementScheduleID,
                at: date
            )
            guard !result.wasAlreadyProcessed else {
                coachWaterLogsToUndo = result.waterLogs
                coachSupplementLogsToUndo = result.supplementLogs
                canUndoCoachReport = !result.waterLogs.isEmpty || !result.supplementLogs.isEmpty
                status = "That Coach report was already saved."
                return result
            }
            guard !result.waterLogs.isEmpty || !result.supplementLogs.isEmpty else { return result }
            coachWaterLogsToUndo = result.waterLogs
            coachSupplementLogsToUndo = result.supplementLogs
            canUndoCoachReport = true
            await refresh()
            status = "Coach report saved."
            return result
        } catch {
            status = "Could not save that Coach report. Try again."
            return nil
        }
    }

    @discardableResult
    func undoCoachReport() async -> Bool {
        guard !isUpdatingCoachReport, canUndoCoachReport else { return false }
        isUpdatingCoachReport = true
        defer { isUpdatingCoachReport = false }
        let waterToDelete = coachWaterLogsToUndo
        let supplementsToDelete = coachSupplementLogsToUndo
        do {
            for log in waterToDelete {
                try await repository.deleteWaterLog(id: log.id)
            }
            for log in supplementsToDelete {
                try await repository.deleteSupplementLog(id: log.id)
            }
            coachWaterLogsToUndo = []
            coachSupplementLogsToUndo = []
            canUndoCoachReport = false
            await refresh()
            status = "Coach report undone."
            return true
        } catch {
            status = "Could not undo the Coach report."
            return false
        }
    }
}
