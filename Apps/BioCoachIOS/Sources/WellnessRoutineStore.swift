import BioCoachDomain
import BioCoachPersistence
import Foundation
import SwiftUI

@MainActor
@Observable
final class WellnessRoutineStore {
    private(set) var snapshot = WellnessRoutineSnapshot()
    private(set) var status: String?
    private(set) var canUndoDeletion = false
    private let repository: any WellnessRoutineRepositoryProtocol
    private var deletedWaterLog: WaterIntakeLog?
    private var deletedSupplementLog: SupplementIntakeLog?
    private var coachWaterLogsToUndo: [WaterIntakeLog] = []
    private var coachSupplementLogsToUndo: [SupplementIntakeLog] = []
    private(set) var canUndoCoachReport = false

    init(repository: any WellnessRoutineRepositoryProtocol = WellnessRoutineRepository.local) {
        self.repository = repository
    }

    func refresh() async {
        do {
            snapshot = try await repository.snapshot()
        } catch {
            status = "Could not load your saved routine."
        }
    }

    func saveWaterRoutine(amountMillilitres: Int, cue: RoutineCue?) async {
        do {
            try await repository.saveWaterRoutine(WaterRoutine(
                bottleAmountMillilitres: amountMillilitres,
                cue: cue
            ))
            await refresh()
            status = "Bottle amount saved."
        } catch {
            status = "Enter a water amount greater than zero."
        }
    }

    func saveSupplementSchedule(
        name: String,
        amount: String,
        unit: String,
        scheduledMinuteOfDay: Int,
        cue: RoutineCue?
    ) async {
        do {
            let schedule = try SupplementSchedule(
                name: name,
                amount: amount,
                unit: unit,
                scheduledMinuteOfDay: scheduledMinuteOfDay,
                cue: cue
            )
            try await repository.saveSupplementSchedule(schedule)
            await refresh()
            status = "Supplement schedule saved."
        } catch {
            status = "Check the supplement name, amount, unit, and time."
        }
    }

    func logWater(at date: Date) async {
        guard snapshot.waterRoutine != nil else {
            status = "Set a bottle amount to use this quick action."
            return
        }
        do {
            let log = try await repository.logConfiguredWater(at: date)
            await refresh()
            status = "Logged \(log.amountMillilitres) mL water."
        } catch {
            status = "Could not log water."
        }
    }

    func logCustomWater(amountMillilitres: Int, at date: Date) async {
        do {
            let log = try await repository.logCustomWater(amountMillilitres: amountMillilitres, at: date)
            await refresh()
            status = "Logged \(log.amountMillilitres) mL water."
        } catch {
            status = "Enter a water amount greater than zero."
        }
    }

    func logSupplement(at date: Date) async {
        guard let schedule = snapshot.activeSupplementSchedule else {
            status = "Add a supplement schedule to use this quick action."
            return
        }
        do {
            let log = try await repository.logScheduledSupplement(id: schedule.id, at: date)
            await refresh()
            status = "Logged \(log.scheduleName)."
        } catch {
            status = "Could not log the scheduled supplement."
        }
    }

    func logCoachReport(
        messageID: UUID,
        waterBottleCount: Int,
        customWaterAmountMillilitres: Int?,
        supplementScheduleID: UUID?,
        at date: Date
    ) async -> CoachWellnessLogResult? {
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

    func undoCoachReport() async {
        guard canUndoCoachReport else { return }
        do {
            for log in coachWaterLogsToUndo {
                try await repository.deleteWaterLog(id: log.id)
            }
            for log in coachSupplementLogsToUndo {
                try await repository.deleteSupplementLog(id: log.id)
            }
            coachWaterLogsToUndo = []
            coachSupplementLogsToUndo = []
            canUndoCoachReport = false
            await refresh()
            status = "Coach report undone."
        } catch {
            status = "Could not undo the Coach report."
        }
    }

    func moveRoutineAnchor(id: String, to date: Date) async {
        do {
            try await repository.moveRoutineAnchor(id: id, to: date)
            await refresh()
            status = "Routine cues moved with their anchor."
        } catch {
            status = "Could not move the routine cue."
        }
    }

    func approveProposal() async {
        guard let proposal = snapshot.pendingProposal else { return }
        do {
            try await repository.approveProposal(id: proposal.id)
            await refresh()
            status = "Supplement schedule updated."
        } catch {
            status = "Could not approve this proposal. Review the current schedule first."
        }
    }

    func rejectProposal() async {
        guard let proposal = snapshot.pendingProposal else { return }
        do {
            try await repository.rejectProposal(id: proposal.id)
            await refresh()
            status = "Current supplement schedule kept."
        } catch {
            status = "Could not dismiss this proposal."
        }
    }

    func confirmPause() async {
        guard let proposal = snapshot.pendingPauseProposal else { return }
        do {
            try await repository.confirmPauseProposal(id: proposal.id)
            await refresh()
            NotificationCenter.default.post(name: .bioCoachRecoveryReminderSettingsChanged, object: nil)
            status = "Routine pause confirmed. Your logs stay available."
        } catch {
            status = "Could not confirm this routine pause. Review the dates and try again."
        }
    }

    func dismissPauseProposal() async {
        guard let proposal = snapshot.pendingPauseProposal else { return }
        do {
            try await repository.dismissPauseProposal(id: proposal.id)
            await refresh()
            status = "No routine pause was applied."
        } catch {
            status = "Could not dismiss this routine pause."
        }
    }

    func endPause(at date: Date) async {
        do {
            try await repository.endPause(at: date)
            await refresh()
            NotificationCenter.default.post(name: .bioCoachRecoveryReminderSettingsChanged, object: nil)
            status = "Routine pause ended. Current evidence will guide the next plan."
        } catch {
            status = "Could not resume this routine."
        }
    }

    func deleteWaterLog(_ log: WaterIntakeLog) async {
        do {
            try await repository.deleteWaterLog(id: log.id)
            deletedWaterLog = log
            deletedSupplementLog = nil
            canUndoDeletion = true
            await refresh()
            status = "Water log deleted."
        } catch {
            status = "Could not delete this water log."
        }
    }

    func deleteSupplementLog(_ log: SupplementIntakeLog) async {
        do {
            try await repository.deleteSupplementLog(id: log.id)
            deletedWaterLog = nil
            deletedSupplementLog = log
            canUndoDeletion = true
            await refresh()
            status = "Supplement log deleted."
        } catch {
            status = "Could not delete this supplement log."
        }
    }

    func undoDeletion() async {
        do {
            if let deletedWaterLog {
                try await repository.restoreWaterLog(deletedWaterLog)
            } else if let deletedSupplementLog {
                try await repository.restoreSupplementLog(deletedSupplementLog)
            } else {
                return
            }
            deletedWaterLog = nil
            deletedSupplementLog = nil
            canUndoDeletion = false
            await refresh()
            status = "Deleted log restored."
        } catch {
            status = "Could not restore the deleted log."
        }
    }
}
