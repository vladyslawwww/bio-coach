public import SpindleDomain

public extension WellnessRoutineRepository {
    func saveRoutinePauses(_ pauses: [RoutinePause]) throws {
        try withFileLock {
            let current = try read()
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                routinePauses: pauses
            ))
        }
    }
}
