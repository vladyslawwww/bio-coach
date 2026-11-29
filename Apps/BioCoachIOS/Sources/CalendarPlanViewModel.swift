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
    let isOfflineMode: Bool

    private let requestTemplate: CalendarPlanRequest
    let now: @Sendable () -> Date
    private let timeZoneProvider: @Sendable () -> TimeZone
    private let makeStoreChanges: @Sendable () -> AsyncStream<Void>

    private(set) var baseRequest: CalendarPlanRequest
    var syncState = CalendarSyncState()
    var dayPlan: CalendarDayPlanResult?
    var savedBlocks: [PlannedActivityBlock] = []
    var lastAction: ReversiblePlanAction?
    var feedbackMessage: String?
    private(set) var isRefreshingPlan = false

    /// Offline / manual timed block inputs
    var manualActivityKind: PlannedActivityKind = .gym {
        didSet {
            if manualActivityKind == .minimumViableSession {
                manualDurationMinutes = CalendarPlanRequest.minimumViableSessionMinutes
            }
        }
    }

    var manualStartHour = 17

    var manualDurationMinutes = 30 {
        didSet {
            if
                manualActivityKind == .minimumViableSession,
                manualDurationMinutes != CalendarPlanRequest.minimumViableSessionMinutes
            {
                manualDurationMinutes = CalendarPlanRequest.minimumViableSessionMinutes
            }
        }
    }

    var effectiveManualDurationMinutes: Int {
        manualActivityKind == .minimumViableSession
            ? CalendarPlanRequest.minimumViableSessionMinutes
            : manualDurationMinutes
    }

    init(
        dataSource: any CalendarDataSourceProtocol,
        repository: any PlannedActivityRepositoryProtocol,
        planner: CalendarSlotPlanner = CalendarSlotPlanner(),
        requestTemplate: CalendarPlanRequest,
        now: @escaping @Sendable () -> Date = Date.init,
        timeZoneProvider: @escaping @Sendable () -> TimeZone = { .autoupdatingCurrent },
        storeChanges: @escaping @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } },
        isOfflineMode: Bool = false
    ) {
        coordinator = CalendarSyncCoordinator(dataSource: dataSource)
        self.repository = repository
        self.planner = planner
        self.requestTemplate = requestTemplate
        self.now = now
        self.timeZoneProvider = timeZoneProvider
        makeStoreChanges = storeChanges
        self.isOfflineMode = isOfflineMode
        baseRequest = Self.buildRequest(
            template: requestTemplate,
            targetDate: now(),
            timeZone: timeZoneProvider()
        )
    }

    var bannerText: String? {
        CalendarPlanFormatter.bannerText(
            feedbackMessage: feedbackMessage,
            isOfflineMode: isOfflineMode,
            phase: syncState.phase,
            dayPlan: dayPlan
        )
    }

    func refreshActiveRequest() {
        baseRequest = Self.buildRequest(
            template: requestTemplate,
            targetDate: now(),
            timeZone: timeZoneProvider()
        )
    }

    func refreshForTabEntry() async {
        await reloadAll()
    }

    func refreshOnForeground() async {
        await reloadAll()
    }

    func observeStoreChanges() async {
        guard !isOfflineMode else { return }
        for await _ in makeStoreChanges() {
            guard !Task.isCancelled else { break }
            await reloadAll()
        }
    }

    func reloadAll() async {
        refreshActiveRequest()
        feedbackMessage = nil
        isRefreshingPlan = true
        dayPlan = nil
        await loadSavedBlocks()
        guard !isOfflineMode else {
            isRefreshingPlan = false
            syncState = CalendarSyncState(phase: .needsPermission)
            recomputePlan()
            return
        }
        let range = planner.fetchRange(for: baseRequest)
        syncState = await coordinator.refresh(startDate: range.startDate, endDate: range.endDate)
        isRefreshingPlan = false
        recomputePlan()
    }

    func connectCalendars() async {
        refreshActiveRequest()
        feedbackMessage = nil
        isRefreshingPlan = true
        dayPlan = nil
        let range = planner.fetchRange(for: baseRequest)
        syncState = await coordinator.requestAccessAndLoad(startDate: range.startDate, endDate: range.endDate)
        isRefreshingPlan = false
        recomputePlan()
    }

    func retrySync() async {
        refreshActiveRequest()
        feedbackMessage = nil
        isRefreshingPlan = true
        dayPlan = nil
        let range = planner.fetchRange(for: baseRequest)
        syncState = await coordinator.retry(startDate: range.startDate, endDate: range.endDate)
        isRefreshingPlan = false
        recomputePlan()
    }

    func toggleCalendar(id: String) async {
        refreshActiveRequest()
        feedbackMessage = nil
        isRefreshingPlan = true
        dayPlan = nil
        let range = planner.fetchRange(for: baseRequest)
        syncState = await coordinator.toggleCalendar(
            id: id,
            startDate: range.startDate,
            endDate: range.endDate
        )
        isRefreshingPlan = false
        recomputePlan()
    }

    func formatSlotSummary(_ block: PlannedActivityBlock) -> String {
        CalendarPlanFormatter.formatSlotSummary(block, timeZoneIdentifier: baseRequest.timeZoneIdentifier)
    }

    func label(for kind: PlannedActivityKind) -> String {
        CalendarPlanFormatter.label(for: kind)
    }

    private static func buildRequest(
        template: CalendarPlanRequest,
        targetDate: Date,
        timeZone: TimeZone
    ) -> CalendarPlanRequest {
        do {
            return try CalendarPlanRequest(
                targetDate: targetDate,
                timeZoneIdentifier: timeZone.identifier,
                dayStartHour24: template.dayStartHour24,
                dayEndHour24: template.dayEndHour24,
                sleepWindDownHour24: template.sleepWindDownHour24,
                preferredGymDurationMinutes: template.preferredGymDurationMinutes,
                preferredWalkDurationMinutes: template.preferredWalkDurationMinutes,
                bufferMinutes: template.bufferMinutes,
                allowMVSFallback: template.allowMVSFallback
            )
        } catch {
            return CalendarPlanRequest.utcDefault(on: targetDate)
        }
    }
}
