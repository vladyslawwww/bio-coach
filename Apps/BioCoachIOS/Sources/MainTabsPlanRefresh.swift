import BioCoachDomain
import BioCoachPersistence

extension ContentView {
    func refreshPlanChanges() async {
        do {
            planChanges = try await planRepository.fetchChanges()
            savedPlans = try await planRepository.fetchAll()
            activityMatches = try await planRepository.fetchMatches()
        } catch {
            health.bannerMessage = "Could not load saved plan changes."
        }
    }
}
