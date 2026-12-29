public import BioCoachDomain
public import Foundation

public extension WellnessRoutineRepository {
    func updateSupplementLog(_ log: SupplementIntakeLog) throws {
        try withFileLock {
            let current = try read()
            guard current.supplementLogs.contains(where: { $0.id == log.id }) else { return }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs.map { $0.id == log.id ? log : $0 },
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func deleteSupplementLog(id: UUID) throws {
        try withFileLock {
            let current = try read()
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs.filter { $0.id != id },
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func restoreSupplementLog(_ log: SupplementIntakeLog) throws {
        try withFileLock {
            let current = try read()
            guard !current.supplementLogs.contains(where: { $0.id == log.id }) else { return }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs + [log],
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }
}
