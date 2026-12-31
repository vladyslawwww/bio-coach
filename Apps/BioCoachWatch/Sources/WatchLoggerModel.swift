import BioCoachDomain
import BioCoachSync
import Foundation
import SwiftUI

enum WatchSyncState: Equatable {
    case idle
    case pending(count: Int)
    case synced
}

@MainActor
@Observable
final class WatchLoggerModel {
    static let exerciseNames: [String] = {
        let legacy = [
            "Bench Press",
            "Squat",
            "Deadlift",
            "Overhead Press",
            "Barbell Row",
            "Pull-up",
        ]
        let seen = Set(legacy.map { $0.lowercased() })
        let catalogNames = ExerciseCatalog.all.map(\.name).filter { !seen.contains($0.lowercased()) }
        return legacy + catalogNames
    }()

    private let services: WatchServices

    private(set) var draft: WatchSessionDraft?
    private(set) var syncState: WatchSyncState = .idle
    private(set) var lastFinishedSessionID: UUID?
    private(set) var errorMessage: String?
    private(set) var editingSetID: UUID?
    var form = WatchSetFormState()

    init(services: WatchServices) {
        self.services = services
    }

    func start() async {
        services.transport.activate()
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
        }
    }

    func finishSession() async {
        await perform {
            let envelope = try await self.services.recorder.finishSession()
            self.draft = nil
            self.editingSetID = nil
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
            try await self.services.outbox.requeueStale(olderThan: now.addingTimeInterval(-60))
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

    private static func describe(_ error: DomainValidationError) -> String {
        switch error {
        case .emptyExerciseName: "Pick an exercise."
        case .emptyRecoveryReminderAction: "Add an action description."
        case .negativeLoad: "Load can't be negative."
        case .nonPositiveReps: "Reps must be 1 or more."
        case let .outOfRange(field, _, min, max): "\(field) must be \(min)-\(max)."
        case .invalidConditioningSession, .invalidCoachHealthRecord: "Check the conditioning session values."
        case .invalidNutritionTargetAgreement: "Nutrition targets must be positive and consistent."
        case .nonPositiveAmount, .emptyRoutineAnchorID, .emptySupplementName, .emptySupplementAmount,
             .invalidScheduledMinute, .incompleteSupplementProposal, .waterRoutineNotConfigured,
             .supplementScheduleNotConfigured, .supplementProposalNotFound, .staleSupplementProposal,
             .invalidRoutinePauseRange, .incompleteRoutinePauseProposal, .routinePauseProposalNotFound,
             .invalidMeasurementSchedule, .invalidBodyMeasurement, .invalidMeasurementSelection:
            "Check the routine details and try again."
        case .invalidCaffeineServingVolume: "Choose a valid serving size."
        case .invalidMembershipEvidence, .invalidVenueBookingIdentity:
            "Check the venue details and try again."
        }
    }
}
