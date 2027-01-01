import Foundation
import SpindleDomain
import SpindleSync
import SwiftUI

enum WatchSyncState: Equatable {
    case idle
    case pending(count: Int)
    case synced
}

@MainActor
@Observable
final class WatchLoggerModel {
    private let services: WatchServices

    private(set) var draft: WatchSessionDraft?
    private(set) var syncState: WatchSyncState = .idle
    private(set) var lastFinishedSessionID: UUID?
    private(set) var errorMessage: String?
    private(set) var editingSetID: UUID?
    var form = WatchSetFormState()
    let rest = WatchRest()
    /// What the iPhone last sent: exercises done lately, and how long to rest.
    let latest: @MainActor () -> WatchHandoff?

    init(services: WatchServices, latest: @escaping @MainActor () -> WatchHandoff?) {
        self.services = services
        self.latest = latest
    }

    func start() async {
        await services.relay.attach(outbox: services.outbox, onChange: { [weak self] in
            await self?.refreshSync()
        })
        await perform {
            self.draft = try await self.services.recorder.currentDraft()
        }
        await retrySync()
    }

    func startSession(minimumViable: Bool) async {
        await perform {
            self.draft = try await self.services.recorder.startSession(isMinimumViableSession: minimumViable)
            self.lastFinishedSessionID = nil
            if let name = self.draft?.sets.last?.exerciseName ?? self.recent.first?.name {
                self.choose(name)
            }
        }
    }

    func saveSet() async {
        await perform {
            if let editingSetID = self.editingSetID {
                self.draft = try await self.services.recorder.updateSet(
                    id: editingSetID,
                    with: self.form.input
                )
                self.editingSetID = nil
            } else {
                self.draft = try await self.services.recorder.addSet(self.form.input)
                self.rest.start(
                    seconds: self.latest()?.restSeconds
                        ?? TrainingStylePreferences.standard.defaultRestSeconds
                )
            }
        }
    }

    func beginEditing(_ set: ExerciseSetLog) {
        editingSetID = set.id
        form = WatchSetFormState(editing: set)
    }

    func cancelEditing() {
        editingSetID = nil
    }

    func deleteSet(id: UUID) async {
        await perform {
            self.draft = try await self.services.recorder.deleteSet(id: id)
            if self.editingSetID == id {
                self.editingSetID = nil
            }
        }
    }

    func discardDraft() async {
        await perform {
            try await self.services.recorder.discardDraft()
            self.draft = nil
            self.editingSetID = nil
            self.rest.skip()
        }
    }

    func finishSession() async {
        await perform {
            let envelope = try await self.services.recorder.finishSession()
            self.draft = nil
            self.editingSetID = nil
            self.rest.skip()
            self.lastFinishedSessionID = envelope.id
        }
        await retrySync()
    }

    func undoFinish() async {
        guard let id = lastFinishedSessionID else { return }
        await perform {
            self.draft = try await self.services.recorder.reopenSession(sessionID: id)
            self.lastFinishedSessionID = nil
        }
        await refreshSync()
    }

    func retrySync() async {
        await perform {
            let now = Date()
            // Sending again is safe: the iPhone keeps each workout once.
            try await self.services.outbox.requeueStale(olderThan: now)
            _ = try await self.services.outbox.flush(now: now)
        }
        await refreshSync()
    }

    func refreshSync() async {
        await perform {
            let entries = try await self.services.outbox.entries()
            self.syncState = entries
                .isEmpty ? (self.lastFinishedSessionID == nil ? .idle : .synced) :
                .pending(count: entries.count)
            if let last = self.lastFinishedSessionID, !entries.contains(where: { $0.id == last }) {
                self.lastFinishedSessionID = nil
                if entries.isEmpty {
                    self.syncState = .synced
                }
            }
        }
    }

    private func perform(_ work: () async throws -> Void) async {
        do {
            try await work()
            errorMessage = nil
        } catch let error as DomainValidationError {
            errorMessage = Self.describe(error)
        } catch {
            errorMessage = "Could not save. Try again."
        }
    }

    /// Only the errors a set can cause. Anything else is a bug the user cannot fix by typing.
    private static func describe(_ error: DomainValidationError) -> String {
        switch error {
        case .emptyExerciseName: "Pick an exercise."
        case .negativeLoad: "Load can't be negative."
        case .nonPositiveReps: "Reps must be 1 or more."
        case let .outOfRange(field, _, min, max): "\(field) must be \(min)-\(max)."
        default: "Could not save. Try again."
        }
    }
}
