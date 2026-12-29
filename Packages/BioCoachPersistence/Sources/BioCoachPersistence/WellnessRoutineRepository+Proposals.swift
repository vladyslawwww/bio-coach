public import BioCoachDomain
public import Foundation

public extension WellnessRoutineRepository {
    func propose(_ proposal: SupplementChangeProposal) throws {
        try withFileLock {
            let current = try read()
            guard current.activeSupplementSchedule?.id == proposal.currentScheduleID else {
                throw DomainValidationError.staleSupplementProposal
            }
            if let pending = current.pendingProposal {
                guard pending == proposal else { throw DomainValidationError.staleSupplementProposal }
                return
            }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: proposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func approveProposal(id: UUID) throws {
        try withFileLock {
            let current = try read()
            guard let proposal = current.pendingProposal, proposal.id == id else {
                throw DomainValidationError.supplementProposalNotFound
            }
            guard current.activeSupplementSchedule?.id == proposal.currentScheduleID else {
                throw DomainValidationError.staleSupplementProposal
            }
            let updatedStack = current.allSupplements.filter { $0.id != proposal.proposedSchedule.id }
                + [proposal.proposedSchedule]
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: proposal.proposedSchedule,
                supplementStack: updatedStack,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func rejectProposal(id: UUID) throws {
        try withFileLock {
            let current = try read()
            guard let proposal = current.pendingProposal, proposal.id == id else {
                throw DomainValidationError.supplementProposalNotFound
            }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause,
                dismissedSupplementProposalKeys: [proposal.evidenceKey]
            ))
        }
    }
}
