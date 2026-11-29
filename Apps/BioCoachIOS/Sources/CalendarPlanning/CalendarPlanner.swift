import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

protocol ActivityPlanStoring: Sendable {
    func fetchAll() async throws -> [PlannedActivityBlock]
    func insert(_ plan: PlannedActivityBlock) async throws
    func delete(id: UUID) async throws
}

extension ActivityPlanRepository: ActivityPlanStoring {}

@MainActor
final class CalendarPlanner: ObservableObject {
    @Published private(set) var calendars: [CalendarSourceInfo] = []
    @Published var selected: Set<String> = []
    @Published var targetCalendarId: String?
    @Published var message = "Choose calendars or plan manually."
    @Published private(set) var suggestion: DateInterval?
    @Published private(set) var plans: [PlannedActivityBlock] = []
    @Published var undoHistory: [UndoAction] = []
    @Published private(set) var isWriting = false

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

    var writableCalendars: [CalendarSourceInfo] {
        calendars.filter(\.allowsContentModifications)
    }

    private static let localRepository = ActivityPlanRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/activity-plans.json")
    )
    private static let localWrites = WriteSession()
    let writes: WriteSession
    let repository: any ActivityPlanStoring
    let source: any CalendarDataSourceProtocol & CalendarEventWriterProtocol
    private var searchID: UUID?

    convenience init(persists: Bool, startsOffline: Bool) {
        self.init(
            repository: persists ? Self.localRepository : ActivityPlanRepository(file: nil),
            source: persists ? EventKitCalendarDataSource() : InMemoryCalendarDataSource(status: .denied),
            startsOffline: startsOffline,
            writes: persists ? Self.localWrites : WriteSession()
        )
    }

    init(
        repository: any ActivityPlanStoring,
        source: any CalendarDataSourceProtocol & CalendarEventWriterProtocol,
        startsOffline: Bool = false,
        writes: WriteSession = WriteSession()
    ) {
        self.repository = repository
        self.source = source
        self.writes = writes
        if startsOffline {
            message = "Offline. You can still plan manually."
        }
    }

    func load() async {
        guard !writes.inProgress else { return }
        do {
            try await reloadPlans()
        } catch {
            message = "Saved plans could not be loaded."
        }
    }

    func reloadPlans() async throws {
        plans = try await repository.fetchAll()
    }

    func startWrite() {
        writes.inProgress = true
        isWriting = true
    }

    func endWrite() {
        writes.inProgress = false
        isWriting = false
    }

    func connect() async {
        do {
            guard try await source.requestAccess() else {
                resetCalendars(message: "Calendar access is off. You can still plan manually.")
                return
            }
            calendars = try await source.fetchCalendars()
            reconcileSelections()
            message = calendars.isEmpty
                ? "No calendars found. You can plan manually."
                : "Select calendars to check for conflicts."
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

    private func resetCalendars(message: String) {
        calendars = []
        selected = []
        targetCalendarId = nil
        self.message = message
    }

    private func reconcileSelections() {
        selected.formIntersection(Set(calendars.map(\.id)))
        let writableIDs = Set(writableCalendars.map(\.id))
        if let existing = targetCalendarId, !writableIDs.contains(existing) {
            targetCalendarId = writableCalendars.first?.id
        } else if targetCalendarId == nil {
            targetCalendarId = writableCalendars.first?.id
        }
    }
}
