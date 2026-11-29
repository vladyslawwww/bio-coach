import BioCoachAnalytics
import EventKit
import SwiftUI

struct LocalCalendarPlan: Identifiable, Codable {
    let id: UUID
    let activity: String
    let start: Date
    let duration: TimeInterval
}

@MainActor
final class CalendarPlanner: ObservableObject {
    @Published var calendars: [EKCalendar] = []
    @Published var selected: Set<String> = []
    @Published var message = "Choose calendars or plan manually."
    @Published var suggestion: DateInterval?
    @Published var plans: [LocalCalendarPlan] = []
    private let store = EKEventStore()
    @Published private(set) var deletedPlans: [LocalCalendarPlan] = []
    private let storageName = "calendarPlans"
    private let persists: Bool

    init(persists: Bool, startsOffline: Bool) {
        self.persists = persists
        if startsOffline {
            message = "Offline. You can still plan manually."
        }
        if persists, let data = UserDefaults.standard.data(forKey: storageName) {
            do {
                plans = try JSONDecoder().decode([LocalCalendarPlan].self, from: data)
            } catch {
                message = "Saved plans could not be loaded."
            }
        }
    }

    func connect() async {
        do {
            guard try await store.requestFullAccessToEvents() else {
                calendars = []
                selected = []
                message = "Calendar access is off. You can still plan manually."
                return
            }
            calendars = store.calendars(for: .event)
            message = calendars.isEmpty
                ? "No calendars found. You can plan manually."
                : "Select calendars to check for conflicts."
        } catch {
            message = "Calendar access failed. You can still plan manually."
        }
    }

    func find(start: Date, end: Date, duration: TimeInterval) {
        guard end > start else {
            message = "End time must be after start time."
            suggestion = nil
            return
        }
        let chosen = calendars.filter { selected.contains($0.calendarIdentifier) }
        let events = chosen.isEmpty ? [] : store.events(matching: store.predicateForEvents(
            withStart: start,
            end: end,
            calendars: chosen
        ))
        let calendarBusy = events.filter { $0.availability != .free && $0.endDate > $0.startDate }.map {
            DateInterval(start: $0.startDate, end: $0.endDate)
        }
        let plannedBusy = plans.map { DateInterval(start: $0.start, duration: $0.duration) }
        suggestion = CalendarSlotFinder().find(
            in: DateInterval(start: start, end: end),
            busy: calendarBusy + plannedBusy,
            duration: duration,
            buffer: 600
        )
        message = suggestion == nil
            ? "No 15-minute window fits. Try another time."
            : "Review the suggested time before saving."
    }

    func save(activity: String) {
        guard let suggestion else { return }
        plans.append(LocalCalendarPlan(
            id: UUID(),
            activity: suggestion.duration == 900 && activity == "Gym" ? "Minimum Viable Session" : activity,
            start: suggestion.start,
            duration: suggestion.duration
        ))
        persist()
        self.suggestion = nil
    }

    func delete(_ plan: LocalCalendarPlan) {
        plans.removeAll { $0.id == plan.id }
        deletedPlans.append(plan)
        persist()
    }

    func undoDelete() {
        guard let deletedPlan = deletedPlans.last else { return }
        let end = deletedPlan.start.addingTimeInterval(deletedPlan.duration)
        guard !plans.contains(where: { plan in
            plan.start < end && plan.start.addingTimeInterval(plan.duration) > deletedPlan.start
        }) else {
            message = "That time is occupied. Remove the conflicting plan before restoring."
            return
        }
        plans.append(deletedPlan)
        plans.sort { $0.start < $1.start }
        deletedPlans.removeLast()
        persist()
    }

    private func persist() {
        guard persists else { return }
        do {
            let data = try JSONEncoder().encode(plans)
            UserDefaults.standard.set(data, forKey: storageName)
        } catch {
            message = "Plans could not be saved."
        }
    }
}
