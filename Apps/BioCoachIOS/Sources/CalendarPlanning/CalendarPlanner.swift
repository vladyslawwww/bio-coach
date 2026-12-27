import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

protocol ActivityPlanStoring: Sendable {
    func fetchAll() async throws -> [PlannedActivityBlock]
    func fetchChanges() async throws -> [ActivityPlanChange]
    func fetchMatches() async throws -> [ActivityMatch]
    func saveMatches(_ matches: [ActivityMatch]) async throws
    func insert(_ plan: PlannedActivityBlock) async throws
    func delete(id: UUID) async throws
    func apply(_ change: ActivityPlanChange) async throws -> ActivityPlanChange
    func rollbackUncommittedChange(_ change: ActivityPlanChange) async throws
    func undo(changeID: UUID, changedAt: Date, undoID: UUID) async throws -> ActivityPlanChange
    func undo(
        changeID: UUID,
        changedAt: Date,
        undoID: UUID,
        restoring plan: PlannedActivityBlock?
    ) async throws -> ActivityPlanChange
}

extension ActivityPlanRepository: ActivityPlanStoring {}

@MainActor
final class CalendarPlanner: ObservableObject {
    static let calendarDeletionSkipReason = "Skipped after the linked workout was deleted from Calendar."

    @Published var calendars: [CalendarSourceInfo] = []
    @Published var selected: Set<String> = []
    @Published var targetCalendarId: String?
    @Published var message = "Choose calendars or plan manually."
    @Published var suggestion: DateInterval?
    @Published var plans: [PlannedActivityBlock] = []
    @Published var overlappingPlanIDs: Set<UUID> = []
    @Published var overlapReasons: [UUID: String] = [:]
    @Published var changes: [ActivityPlanChange] = []
    @Published var undoHistory: [UndoAction] = []
    @Published var isWriting = false
    @Published var pendingDeletionConfirmation: PlannedActivityBlock?
    @Published var routinePauseProposal: RoutinePauseProposal?

    enum UndoAction {
        case edit(before: PlannedActivityBlock, after: PlannedActivityBlock)
        case delete(PlannedActivityBlock)
    }

    @MainActor
    final class WriteSession {
        var inProgress = false
        var repair: (() async throws -> Void)?
    }

    var needsRepair: Bool {
        writes.repair != nil
    }

    var skippedPlanIDs: Set<UUID> {
        Set(changes.changesStillInEffect.filter { $0.reason == Self.calendarDeletionSkipReason }
            .map(\.planID))
    }

    var writableCalendars: [CalendarSourceInfo] {
        calendars.filter(\.allowsContentModifications)
    }

    var canUndoLatestChange: Bool {
        guard let change = changes.last, change.canUndo else { return false }
        return plans.first(where: { $0.id == change.planID }) == change.after
    }

    private static let localWrites = WriteSession()
    let writes: WriteSession
    let repository: any ActivityPlanStoring
    let preferenceRepository: CoachPreferenceRepository
    let routineRepository: any WellnessRoutineRepositoryProtocol
    let source: any CalendarDataSourceProtocol & CalendarEventWriterProtocol
    let initialPlans: [PlannedActivityBlock]
    let starterWeek: StarterWeek?
    let now: @Sendable () -> Date
    var searchID: UUID?
    var conflictsByPlan: [UUID: Set<String>] = [:]

    convenience init(
        persists: Bool,
        startsOffline: Bool,
        repository: (any ActivityPlanStoring)? = nil,
        initialPlans: [PlannedActivityBlock] = [],
        starterWeek: StarterWeek? = nil,
        routineRepository: (any WellnessRoutineRepositoryProtocol)? = nil,
        preferenceRepository: CoachPreferenceRepository = .local,
        source: (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)? = nil,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.init(
            repository: repository ??
                (persists ? ActivityPlanRepository.local : ActivityPlanRepository(file: nil)),
            source: source ??
                (persists ? EventKitCalendarDataSource() : InMemoryCalendarDataSource(status: .denied)),
            startsOffline: startsOffline,
            writes: persists ? Self.localWrites : WriteSession(),
            initialPlans: initialPlans,
            starterWeek: starterWeek,
            routineRepository: routineRepository,
            preferenceRepository: preferenceRepository,
            now: now
        )
    }

    init(
        repository: (any ActivityPlanStoring)? = nil,
        source: any CalendarDataSourceProtocol & CalendarEventWriterProtocol,
        startsOffline: Bool = false,
        writes: WriteSession = WriteSession(),
        initialPlans: [PlannedActivityBlock] = [],
        starterWeek: StarterWeek? = nil,
        routineRepository: (any WellnessRoutineRepositoryProtocol)? = nil,
        preferenceRepository: CoachPreferenceRepository = .local,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.repository = repository ?? ActivityPlanRepository.local
        self.preferenceRepository = preferenceRepository
        self.routineRepository = routineRepository ?? WellnessRoutineRepository.local
        self.source = source
        self.writes = writes
        self.initialPlans = initialPlans
        self.starterWeek = starterWeek
        self.now = now
        if startsOffline {
            message = "Offline. You can still plan manually."
        }
    }
}

extension CalendarPlanner {
    func dismissDeletionConfirmation(for planID: UUID) {
        guard pendingDeletionConfirmation?.id == planID else { return }
        pendingDeletionConfirmation = nil
    }

    func clearDeletionConfirmation() {
        pendingDeletionConfirmation = nil
    }

    func offerDeletionConfirmation(for plan: PlannedActivityBlock) {
        guard pendingDeletionConfirmation == nil else { return }
        pendingDeletionConfirmation = plan
        message = "Did you delete this workout from Calendar?"
    }
}

extension CalendarPlanner {
    func loadActivityMatches() async -> [ActivityMatch] {
        do {
            return try await repository.fetchMatches()
        } catch {
            message = "Saved activity matches could not be loaded."
            return []
        }
    }

    func saveMatches(_ matches: [ActivityMatch]) async {
        do {
            try await repository.saveMatches(matches)
        } catch {
            message = "Activity matches could not be saved."
        }
    }
}
