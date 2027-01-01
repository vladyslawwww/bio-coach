import SpindleDomain
import SpindlePersistence
import SwiftUI

/// Cardio, mobility and rehab sessions logged in Spindle.
@MainActor
@Observable
final class CardioStore {
    private let repository: ConditioningSessionRepository
    private(set) var sessions: [ConditioningSession] = []

    init(repository: ConditioningSessionRepository) {
        self.repository = repository
    }

    func refresh() async throws {
        sessions = try await repository.sessions()
    }

    func save(_ session: ConditioningSession) async throws {
        try await repository.save(session)
        try await refresh()
    }

    func remove(_ id: UUID) async throws -> ConditioningSession? {
        let removed = try await repository.remove(id)
        try await refresh()
        return removed
    }
}
