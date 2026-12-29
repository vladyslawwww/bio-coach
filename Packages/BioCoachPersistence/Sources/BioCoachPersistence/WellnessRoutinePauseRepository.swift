public import BioCoachDomain
public import Foundation

public extension WellnessRoutineRepository {
    func proposePause(_ proposal: RoutinePauseProposal) throws {
        try withFileLock {
            let current = try read()
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: proposal,
                routinePause: current.routinePause
            ))
        }
    }

    func confirmPauseProposal(id: UUID) throws {
        try withFileLock {
            let current = try read()
            guard let proposal = current.pendingPauseProposal, proposal.id == id else {
                throw DomainValidationError.routinePauseProposalNotFound
            }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                routinePause: proposal.confirming()
            ))
        }
    }

    func dismissPauseProposal(id: UUID) throws {
        try withFileLock {
            let current = try read()
            guard current.pendingPauseProposal?.id == id else {
                throw DomainValidationError.routinePauseProposalNotFound
            }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                routinePause: current.routinePause
            ))
        }
    }

    func endPause(at date: Date) throws {
        try withFileLock {
            let current = try read()
            guard let pause = current.routinePause else { return }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: pause.ending(at: date)
            ))
        }
    }
}
