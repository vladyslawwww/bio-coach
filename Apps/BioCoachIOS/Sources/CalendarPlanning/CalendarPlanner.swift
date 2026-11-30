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
    func undo(changeID: UUID, changedAt: Date, undoID: UUID) async throws -> ActivityPlanChange
}

extension ActivityPlanRepository: ActivityPlanStoring {}

@MainActor
final class CalendarPlanner: ObservableObject {
    static let calendarDeletionSkipReason = "Skipped after the linked workout was deleted from Calendar."

    @Published private(set) var calendars: [CalendarSourceInfo] = []
    @Published var selected: Set<String> = []
    @Published var targetCalendarId: String?
    @Published var message = "Choose calendars or plan manually."
    @Published private(set) var suggestion: DateInterval?
    @Published private(set) var plans: [PlannedActivityBlock] = []
    @Published var overlappingPlanIDs: Set<UUID> = []
    @Published var overlapReasons: [UUID: String] = [:]
    @Published private(set) var changes: [ActivityPlanChange] = []
    @Published var undoHistory: [UndoAction] = []
    @Published private(set) var isWriting = false
    @Published private(set) var pendingDeletionConfirmation: PlannedActivityBlock?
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
        Set(changes.filter { $0.reason == Self.calendarDeletionSkipReason }.map(\.planID))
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
    private let initialPlans: [PlannedActivityBlock]
    let starterWeek: StarterWeek?
    private var searchID: UUID?
    var conflictsByPlan: [UUID: Set<String>] = [:]

    convenience init(
        persists: Bool,
        startsOffline: Bool,
        repository: (any ActivityPlanStoring)? = nil,
        initialPlans: [PlannedActivityBlock] = [],
        starterWeek: StarterWeek? = nil,
        routineRepository: (any WellnessRoutineRepositoryProtocol)? = nil,
        preferenceRepository: CoachPreferenceRepository = .local,
        source: (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)? = nil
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
            preferenceRepository: preferenceRepository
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
        preferenceRepository: CoachPreferenceRepository = .local
    ) {
        self.repository = repository ?? ActivityPlanRepository.local
        self.preferenceRepository = preferenceRepository
        self.routineRepository = routineRepository ?? WellnessRoutineRepository.local
        self.source = source
        self.writes = writes
        self.initialPlans = initialPlans
        self.starterWeek = starterWeek
        if startsOffline {
            message = "Offline. You can still plan manually."
        }
    }

    func load() async {
        guard !writes.inProgress else { return }
        do {
            try await reloadPlans()
            if plans.isEmpty, !initialPlans.isEmpty {
                for plan in initialPlans {
                    try await repository.insert(plan)
                }
                try await reloadPlans()
            }
            changes = try await repository.fetchChanges()
            await loadRoutinePauseProposal()
        } catch {
            message = "Saved plans could not be loaded."
        }
    }

    func reloadPlans() async throws {
        plans = try await repository.fetchAll()
        changes = try await repository.fetchChanges()
        for change in changes where change.reason == Self.calendarDeletionSkipReason {
            overlapReasons[change.planID] = change.reason
        }
    }

    func applyRecovery(_ plan: PlannedActivityBlock, alternative: MissedSessionAlternative) async {
        await write(failureMessage: "Could not save this recovery choice.") {
            guard try await repository.fetchAll().first(where: { $0.id == plan.id }) == plan else {
                throw WriteError.stalePlan
            }
            let updatedPlan: PlannedActivityBlock?
            switch alternative.kind {
            case .shorter, .later:
                guard let startDate = alternative.startDate, let endDate = alternative.endDate else {
                    throw ActivityPlanConflict.invalidDuration
                }
                updatedPlan = PlannedActivityBlock(
                    id: plan.id,
                    activityKind: alternative.kind == .shorter ? .minimumViableSession : plan.activityKind,
                    startDate: startDate,
                    endDate: endDate,
                    calendarEventId: plan.calendarEventId,
                    targetCalendarId: plan.targetCalendarId,
                    reservationKey: plan.reservationKey,
                    createdAt: plan.createdAt
                )
            case .rest:
                updatedPlan = nil
            }
            let change = ActivityPlanChange(
                planID: plan.id,
                before: plan,
                after: updatedPlan,
                reason: alternative.reason,
                changedAt: Date()
            )
            _ = try await repository.apply(change)
            try await reloadPlans()
            return alternative.kind == .rest ? "Plan closed for rest." : "Saved recovery plan."
        }
    }

    func undoRecovery(_ change: ActivityPlanChange) async {
        await write(failureMessage: "This plan changed again, so the undo is no longer current.") {
            _ = try await repository.undo(changeID: change.id, changedAt: Date(), undoID: UUID())
            try await reloadPlans()
            return "Undid the latest plan change."
        }
    }

    func startWrite() {
        writes.inProgress = true
        isWriting = true
    }

    func endWrite() {
        writes.inProgress = false
        isWriting = false
    }

    func connect(availability: DateInterval? = nil) async {
        do {
            guard try await source.requestAccess() else {
                resetCalendars(message: "Calendar access is off. You can still plan manually.")
                return
            }
            calendars = try await source.fetchCalendars()
            try await reloadPlans()
            reconcileSelections()
            do {
                try await proposeRoutinePauseIfNeeded(in: availability)
            } catch {
                message = "Calendar loaded, but a routine pause suggestion could not be saved."
            }
            message = calendars.isEmpty
                ? "No calendars found. You can plan manually."
                : "Select calendars to check for conflicts."
            await reconcileLinkedPlans(in: availability)
            if
                targetCalendarId == nil,
                let savedCalendarId = plans.first(where: { $0.reservationKey != nil })?.targetCalendarId,
                writableCalendars.contains(where: { $0.id == savedCalendarId })
            {
                targetCalendarId = savedCalendarId
            }
            if let targetCalendarId, let starterWeek {
                await reserveStarterWeek(starterWeek, in: targetCalendarId)
            }
        } catch {
            resetCalendars(message: "Calendar access failed. You can still plan manually.")
        }
    }

    func clearSuggestion() {
        searchID = nil
        suggestion = nil
    }

    func find(start: Date, end: Date, duration: TimeInterval) async {
        clearSuggestion()
        guard end > start else {
            message = "End time must be after start time."
            return
        }
        let id = UUID()
        searchID = id
        do {
            let busy = selected.isEmpty ? [] : try await source.fetchBusyWindows(
                calendarIds: selected,
                startDate: start,
                endDate: end
            )
            guard searchID == id else { return }
            let occupied = busy.map { DateInterval(start: $0.startDate, end: $0.endDate) }
                + plans.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            let window = DateInterval(start: start, end: end)
            let preferenceStart = try await preferredStart(in: window)
            suggestion = CalendarSlotFinder().find(
                in: window,
                busy: occupied,
                duration: duration,
                buffer: 600,
                preferredStart: preferenceStart
            )
            message = suggestion == nil
                ? "No 15-minute window fits. Try another time."
                : "Review the suggested time before saving."
        } catch {
            guard searchID == id else { return }
            message = "Could not read selected calendars. Deselect them to plan manually."
        }
    }

    private func resetCalendars(message: String) {
        calendars = []
        selected = []
        targetCalendarId = nil
        pendingDeletionConfirmation = nil
        self.message = message
    }

    private func reconcileSelections() {
        selected.formIntersection(Set(calendars.map(\.id)))
        let writableIDs = Set(writableCalendars.map(\.id))
        if let existing = targetCalendarId, !writableIDs.contains(existing) {
            targetCalendarId = nil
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
