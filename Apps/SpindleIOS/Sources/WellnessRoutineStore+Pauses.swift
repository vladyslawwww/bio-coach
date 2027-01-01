import SpindleDomain

extension WellnessRoutineStore {
    func saveRoutinePauses(_ pauses: [RoutinePause]) async -> Bool {
        do {
            try await repository.saveRoutinePauses(pauses)
            await refresh()
            return true
        } catch {
            status = "Could not save the routine pause."
            return false
        }
    }
}
