import BioCoachPersistence

@MainActor
extension TrainingSessionStore {
    func selectDraftMachine(_ machineID: String) {
        coordinator.selectDraftMachine(machineID)
    }

    func swapDraftMachine(to machineID: String) {
        Task { await coordinator.swapDraftMachine(to: machineID) }
    }

    func undoMachineSwapDefault(venueID: String, exerciseID: String, originalMachineID: String) {
        Task {
            await coordinator.undoMachineSwapDefault(
                venueID: venueID,
                exerciseID: exerciseID,
                originalMachineID: originalMachineID
            )
        }
    }
}
