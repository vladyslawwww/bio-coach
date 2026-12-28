public import BioCoachDomain
public import Foundation

public extension WellnessRoutineRepository {
    func saveWaterRoutine(_ routine: WaterRoutine?) throws {
        let current = try read()
        try write(WellnessRoutineSnapshot(
            waterRoutine: routine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    func saveSupplementSchedule(_ schedule: SupplementSchedule?) throws {
        let current = try read()
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: schedule,
            pendingProposal: schedule == current.activeSupplementSchedule ? current.pendingProposal : nil,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    func saveAndLogSupplementSchedule(
        _ schedule: SupplementSchedule,
        at date: Date
    ) throws -> SupplementIntakeLog {
        let current = try read()
        let log = try SupplementIntakeLog(
            scheduleID: schedule.id,
            scheduleName: schedule.name,
            amount: schedule.amount,
            unit: schedule.unit,
            loggedAt: date
        )
        var updatedStack = current.allSupplements.filter { $0.id != schedule.id }
        updatedStack.append(schedule)
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: schedule,
            supplementStack: updatedStack,
            pendingProposal: schedule == current.activeSupplementSchedule ? current.pendingProposal : nil,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs + [log],
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
        return log
    }

    func deleteSupplementSchedule(id: UUID) throws {
        let current = try read()
        guard current.activeSupplementSchedule?.id == id else { return }
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            pendingProposal: nil,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    func moveRoutineAnchor(id: String, to time: Date) throws {
        let current = try read()
        try write(WellnessRoutineSnapshot(
            waterRoutine: moved(current.waterRoutine, anchorID: id, to: time),
            activeSupplementSchedule: moved(current.activeSupplementSchedule, anchorID: id, to: time),
            pendingProposal: moved(current.pendingProposal, anchorID: id, to: time),
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    private func moved(_ water: WaterRoutine?, anchorID: String, to time: Date) throws -> WaterRoutine? {
        guard let water, water.cue?.anchorID == anchorID else { return water }
        return try WaterRoutine(
            bottleAmountMillilitres: water.bottleAmountMillilitres,
            dailyGoalMillilitres: water.dailyGoalMillilitres,
            cue: water.cue?.movingAnchor(to: time)
        )
    }

    private func moved(
        _ schedule: SupplementSchedule?,
        anchorID: String,
        to time: Date
    ) throws -> SupplementSchedule? {
        guard let schedule, schedule.cue?.anchorID == anchorID else { return schedule }
        return try SupplementSchedule(
            id: schedule.id,
            name: schedule.name,
            amount: schedule.amount,
            unit: schedule.unit,
            scheduledMinuteOfDay: schedule.scheduledMinuteOfDay,
            timingSlot: schedule.timingSlot,
            notes: schedule.notes,
            cue: schedule.cue?.movingAnchor(to: time)
        )
    }

    private func moved(
        _ proposal: SupplementChangeProposal?,
        anchorID: String,
        to time: Date
    ) throws -> SupplementChangeProposal? {
        guard
            let proposal,
            let schedule = try moved(proposal.proposedSchedule, anchorID: anchorID, to: time)
        else {
            return proposal
        }
        return try SupplementChangeProposal(
            id: proposal.id,
            currentScheduleID: proposal.currentScheduleID,
            proposedSchedule: schedule,
            reason: proposal.reason,
            evidence: proposal.evidence,
            uncertainty: proposal.uncertainty,
            createdAt: proposal.createdAt
        )
    }
}
