import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

@MainActor
final class CalendarPlanner: ObservableObject {
    @Published private(set) var calendars: [CalendarSourceInfo] = []
    @Published var selected: Set<String> = []
    @Published private(set) var message = "Choose calendars or plan manually."
    @Published private(set) var suggestion: DateInterval?
    @Published private(set) var plans: [PlannedActivityBlock] = []
    @Published private(set) var deletedPlans: [PlannedActivityBlock] = []

    private static let localRepository = ActivityPlanRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/activity-plans.json")
    )
    private let repository: ActivityPlanRepository
    private let source: any CalendarDataSourceProtocol
    private var searchID: UUID?

    init(persists: Bool, startsOffline: Bool) {
        repository = persists ? Self.localRepository : ActivityPlanRepository(file: nil)
        source = persists ? EventKitCalendarDataSource() : InMemoryCalendarDataSource(status: .denied)
        if startsOffline {
            message = "Offline. You can still plan manually."
        }
    }

    func load() async {
        do {
            plans = try await repository.fetchAll()
        } catch {
            message = "Saved plans could not be loaded."
        }
    }

    func connect() async {
        do {
            guard try await source.requestAccess() else {
                calendars = []
                selected = []
                message = "Calendar access is off. You can still plan manually."
                return
            }
            calendars = try await source.fetchCalendars()
            let validIDs = Set(calendars.map(\.id))
            selected.formIntersection(validIDs)
            message = calendars.isEmpty
                ? "No calendars found. You can plan manually."
                : "Select calendars to check for conflicts."
        } catch {
            calendars = []
            selected = []
            message = "Calendar access failed. You can still plan manually."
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
            suggestion = CalendarSlotFinder().find(
                in: DateInterval(start: start, end: end),
                busy: occupied,
                duration: duration,
                buffer: 600
            )
            message = suggestion == nil
                ? "No 15-minute window fits. Try another time."
                : "Review the suggested time before saving."
        } catch {
            guard searchID == id else { return }
            message = "Could not read selected calendars. Deselect them to plan manually."
        }
    }

    func save(activity: PlannedActivityKind) async {
        guard let suggestion else { return }
        let kind = suggestion.duration == 900 && activity == .gym ? .minimumViableSession : activity
        let plan = PlannedActivityBlock(
            activityKind: kind,
            startDate: suggestion.start,
            endDate: suggestion.end,
            createdAt: Date()
        )
        clearSuggestion()
        await insert(plan)
    }

    func delete(_ plan: PlannedActivityBlock) async {
        do {
            try await repository.delete(id: plan.id)
            deletedPlans.append(plan)
            await load()
        } catch {
            message = "Could not delete the plan."
        }
    }

    func undoDelete() async {
        guard let plan = deletedPlans.last else { return }
        if await insert(plan) {
            deletedPlans.removeAll { $0.id == plan.id }
        }
    }

    @discardableResult
    private func insert(_ plan: PlannedActivityBlock) async -> Bool {
        do {
            try await repository.insert(plan)
            await load()
            return true
        } catch ActivityPlanConflict.overlapsExistingPlan {
            message = "That time is occupied. Choose another slot or remove the conflicting plan."
        } catch {
            message = "Could not save the plan."
        }
        return false
    }
}
