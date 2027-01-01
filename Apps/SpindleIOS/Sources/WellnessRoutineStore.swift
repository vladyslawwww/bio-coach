import Foundation
import SpindleDomain
import SpindlePersistence
import SwiftUI

/// Water, caffeine, supplements and pauses as the screens and Coach see them.
@MainActor
@Observable
final class WellnessRoutineStore {
    private(set) var snapshot = WellnessRoutineSnapshot()
    /// What the last action did, in words for the user.
    private(set) var status: String?
    let repository: WellnessRoutineRepository

    init(repository: WellnessRoutineRepository = .local) {
        self.repository = repository
    }

    func refresh() async {
        do {
            snapshot = try await repository.snapshot()
        } catch {
            status = "Could not load your saved routine."
        }
    }

    /// Saves a change and refreshes. Returns nil and sets `status` to `failure` if it was not saved.
    func change<Result: Sendable>(
        failure: String,
        success: (Result) -> String,
        _ body: @Sendable (inout WellnessRoutineSnapshot) throws -> Result
    ) async -> Result? {
        do {
            let result = try await repository.update(body)
            await refresh()
            status = success(result)
            return result
        } catch {
            status = failure
            return nil
        }
    }

    func saveRoutinePauses(_ pauses: [RoutinePause]) async -> Bool {
        await change(
            failure: "Could not save the routine pause.",
            success: { _ in "Saved the routine pause." },
            { $0.routinePauses = pauses }
        ) != nil
    }
}
