import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

/// Reversible persistence action supporting one-tap undo for both save and delete operations.
enum ReversiblePlanAction: Equatable, Sendable {
    case saved(PlannedActivityBlock)
    case deleted(PlannedActivityBlock)

    var buttonTitle: String {
        switch self {
        case .saved:
            "Undo Plan"
        case .deleted:
            "Restore Deleted Plan"
        }
    }
}

/// View model connecting `CalendarSyncCoordinator`, `CalendarSlotPlanner`, and
/// `PlannedActivityRepositoryProtocol`.
@MainActor
@Observable
final class CalendarPlanViewModel {
    let coordinator: CalendarSyncCoordinator
    let repository: any PlannedActivityRepositoryProtocol
    let planner: CalendarSlotPlanner
    let baseRequest: CalendarPlanRequest
    let isOfflineMode: Bool

    var syncState = CalendarSyncState()
    var dayPlan: CalendarDayPlanResult?
    var savedBlocks: [PlannedActivityBlock] = []
    var lastAction: ReversiblePlanAction?
    var feedbackMessage: String?
    var hasLoaded = false

    // Offline / manual timed block inputs
    var manualActivityKind: PlannedActivityKind = .gym
    var manualStartHour = 17
    var manualDurationMinutes = 30

    init(
        dataSource: any CalendarDataSourceProtocol,
        repository: any PlannedActivityRepositoryProtocol,
        planner: CalendarSlotPlanner = CalendarSlotPlanner(),
        baseRequest: CalendarPlanRequest,
        isOfflineMode: Bool = false
    ) {
        coordinator = CalendarSyncCoordinator(dataSource: dataSource)
        self.repository = repository
        self.planner = planner
        self.baseRequest = baseRequest
        self.isOfflineMode = isOfflineMode
    }

    var bannerText: String? {
        CalendarPlanFormatter.bannerText(
            feedbackMessage: feedbackMessage,
            isOfflineMode: isOfflineMode,
            phase: syncState.phase,
            dayPlan: dayPlan
        )
    }

    func loadIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reloadAll()
    }

    func reloadAll() async {
        feedbackMessage = nil
        await loadSavedBlocks()
        guard !isOfflineMode else {
            syncState = CalendarSyncState(phase: .needsPermission)
            recomputePlan()
            return
        }
        let range = planner.fetchRange(for: baseRequest)
        syncState = await coordinator.refresh(startDate: range.startDate, endDate: range.endDate)
        recomputePlan()
    }

    func connectCalendars() async {
        feedbackMessage = nil
        let range = planner.fetchRange(for: baseRequest)
        syncState = await coordinator.requestAccessAndLoad(startDate: range.startDate, endDate: range.endDate)
        recomputePlan()
    }

    func retrySync() async {
        feedbackMessage = nil
        let range = planner.fetchRange(for: baseRequest)
        syncState = await coordinator.retry(startDate: range.startDate, endDate: range.endDate)
        recomputePlan()
    }

    func toggleCalendar(id: String) async {
        feedbackMessage = nil
        let range = planner.fetchRange(for: baseRequest)
        syncState = await coordinator.toggleCalendar(
            id: id,
            startDate: range.startDate,
            endDate: range.endDate
        )
        recomputePlan()
    }

    func formatSlotSummary(_ block: PlannedActivityBlock) -> String {
        CalendarPlanFormatter.formatSlotSummary(block, timeZoneIdentifier: baseRequest.timeZoneIdentifier)
    }

    func label(for kind: PlannedActivityKind) -> String {
        CalendarPlanFormatter.label(for: kind)
    }
}
