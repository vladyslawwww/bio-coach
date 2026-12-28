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
    /// Atomically deletes a group of sets across one or more sessions, rolling back on partial failure.
    func deleteDirectSets(
        _ targets: [(sessionID: UUID, setID: UUID)]
    ) async throws -> [DeletedDirectSetRecord] {
        try await serializedDirectWrite {
            let grouped = Dictionary(grouping: targets, by: \.sessionID)
            let plan = buildBatchDeletionPlan(grouped: grouped)
            var applied: [WorkoutSession] = []
            do {
                for step in plan.steps {
                    try await applyBatchDeletionStep(step)
                    applied.append(step.original)
                }
            } catch {
                for previous in applied {
                    do { try await repository.upsert(previous) } catch {}
                }
                throw error
            }
            applyBatchDeletionToHistory(plan.steps)
            return plan.removed
        }
    }

    /// Atomically restores multiple deleted sets in ascending original index order.
    func restoreDirectSets(_ records: [DeletedDirectSetRecord]) async throws {
        for record in records.sorted(by: { $0.index < $1.index }) {
            try await restoreDirectSet(record.set, templateSession: record.session, atIndex: record.index)
        }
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

    private func applyBatchDeletionStep(_ step: BatchDeletionStep) async throws {
        if let updated = step.updated {
            try await repository.upsert(updated)
        } else {
            try await repository.delete(id: step.original.id)
        }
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
