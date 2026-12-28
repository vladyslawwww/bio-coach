import BioCoachDomain
import BioCoachPersistence
import SwiftUI

@MainActor
@Observable
final class ProgressGoalStore {
    private let repository: ProgressGoalRepository
    private(set) var current = ProgressGoals()
    private(set) var status: String?

    init(repository: ProgressGoalRepository = ProgressGoalRepository()) {
        self.repository = repository
    }

    func refresh() async {
        do {
            current = try await repository.load()
            status = nil
        } catch {
            status = "Could not load progress goals."
        }
    }

    func replace(_ goals: ProgressGoals, ifCurrent expected: ProgressGoals) async -> Bool {
        do {
            let replaced = try await repository.replace(goals, ifCurrent: expected)
            await refresh()
            if !replaced {
                status = "Goals changed. Review the current values and try again."
            }
            return replaced
        } catch {
            status = "Could not save progress goals."
            return false
        }
    }
}
