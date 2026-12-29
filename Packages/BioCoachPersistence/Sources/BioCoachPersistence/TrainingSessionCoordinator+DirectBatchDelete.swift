public import BioCoachDomain
public import Foundation

public struct DeletedDirectSetRecord: Codable, Equatable, Sendable {
    public let session: WorkoutSession
    public let set: ExerciseSetLog
    public let index: Int

    public init(session: WorkoutSession, set: ExerciseSetLog, index: Int) {
        self.session = session
        self.set = set
        self.index = index
    }
}

public extension TrainingSessionCoordinator {
    /// Atomically deletes a group of sets across one or more sessions in a single batch transaction.
    func deleteDirectSets(
        _ targets: [(sessionID: UUID, setID: UUID)]
    ) async throws -> [DeletedDirectSetRecord] {
        try await serializedDirectWrite {
            let grouped = Dictionary(grouping: targets, by: \.sessionID)
            let plan = buildBatchDeletionPlan(grouped: grouped)
            let upserts = plan.steps.compactMap(\.updated)
            let deleteIDs = plan.steps.compactMap { $0.updated == nil ? $0.original.id : nil }
            guard !upserts.isEmpty || !deleteIDs.isEmpty else { return [] }
            try await repository.applyBatch(upserts: upserts, deleteIDs: deleteIDs)
            applyBatchDeletionToHistory(plan.steps)
            return plan.removed
        }
    }

    /// Atomically restores multiple deleted sets across one or more sessions in a single batch transaction.
    func restoreDirectSets(_ records: [DeletedDirectSetRecord]) async throws {
        try await serializedDirectWrite {
            let grouped = Dictionary(grouping: records, by: \.session.id)
            var restoredSessions: [WorkoutSession] = []
            for (sessionID, sessionRecords) in grouped {
                let sorted = sessionRecords.sorted { $0.index < $1.index }
                guard let template = sorted.first?.session else { continue }
                let restored = buildRestoredSession(
                    sessionID: sessionID,
                    template: template,
                    records: sorted
                )
                restoredSessions.append(restored)
            }
            guard !restoredSessions.isEmpty else { return }
            try await repository.applyBatch(upserts: restoredSessions, deleteIDs: [])
            for session in restoredSessions {
                replaceInHistory(session)
            }
        }
    }

    private func buildRestoredSession(
        sessionID: UUID,
        template: WorkoutSession,
        records: [DeletedDirectSetRecord]
    ) -> WorkoutSession {
        if let existing = state.history.first(where: { $0.id == sessionID }) {
            var sets = existing.sets
            for record in records where !sets.contains(where: { $0.id == record.set.id }) {
                let clamped = min(max(record.index, 0), sets.count)
                sets.insert(record.set, at: clamped)
            }
            return replacingSets(in: existing, with: sets, bumpDuration: false)
        }
        return replacingSets(in: template, with: records.map(\.set), bumpDuration: false)
    }

    private struct BatchDeletionStep {
        let original: WorkoutSession
        let updated: WorkoutSession?
    }

    private func buildBatchDeletionPlan(
        grouped: [UUID: [(sessionID: UUID, setID: UUID)]]
    ) -> (steps: [BatchDeletionStep], removed: [DeletedDirectSetRecord]) {
        var steps: [BatchDeletionStep] = []
        var removed: [DeletedDirectSetRecord] = []
        for (sessionID, items) in grouped {
            guard let session = state.history.first(where: { $0.id == sessionID }) else { continue }
            let targetIDs = Set(items.map(\.setID))
            let matched = session.sets.enumerated().filter { targetIDs.contains($0.element.id) }
            guard !matched.isEmpty else { continue }
            removed += matched.map {
                DeletedDirectSetRecord(session: session, set: $0.element, index: $0.offset)
            }
            let remaining = session.sets.filter { !targetIDs.contains($0.id) }
            let updated = remaining.isEmpty
                ? nil
                : replacingSets(in: session, with: remaining, bumpDuration: false)
            steps.append(BatchDeletionStep(original: session, updated: updated))
        }
        return (steps, removed)
    }

    private func applyBatchDeletionToHistory(_ steps: [BatchDeletionStep]) {
        for step in steps {
            if let updated = step.updated {
                replaceInHistory(updated)
            } else {
                state.history.removeAll { $0.id == step.original.id }
            }
        }
    }
}
