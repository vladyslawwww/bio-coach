import BioCoachAnalytics
import EventKit
import SwiftUI

extension AccessibilityID {
    static let calendarTitle = "biocoach.calendar.title"
    static let calendarConnect = "biocoach.calendar.connect"
    static let calendarFind = "biocoach.calendar.find"
    static let calendarSave = "biocoach.calendar.save"
    static let calendarDelete = "biocoach.calendar.delete"
    static let calendarUndo = "biocoach.calendar.undo"
    static let calendarStatus = "biocoach.calendar.status"
    static let calendarSuggestion = "biocoach.calendar.suggestion"
    static let calendarActivity = "biocoach.calendar.activity"
    static let calendarStart = "biocoach.calendar.start"
    static let calendarEnd = "biocoach.calendar.end"
}

private struct LocalCalendarPlan: Identifiable, Codable {
    let id: UUID
    let activity: String
    let start: Date
    let duration: TimeInterval
}

@MainActor
private final class CalendarPlanner: ObservableObject {
    @Published var calendars: [EKCalendar] = []
    @Published var selected: Set<String> = []
    @Published var message = "Choose calendars or plan manually."
    @Published var suggestion: DateInterval?
    @Published var plans: [LocalCalendarPlan] = []
    private let store = EKEventStore()
    @Published private(set) var deletedPlan: LocalCalendarPlan?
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
        deletedPlan = plan
        persist()
    }

    func undoDelete() {
        guard let deletedPlan else { return }
        plans.append(deletedPlan)
        plans.sort { $0.start < $1.start }
        self.deletedPlan = nil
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

struct CalendarPlanView: View {
    @StateObject private var planner: CalendarPlanner
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(4 * 3600)
    @State private var activity = "Gym"

    init(persists: Bool = true, startsOffline: Bool = false) {
        _planner = StateObject(wrappedValue: CalendarPlanner(
            persists: persists,
            startsOffline: startsOffline
        ))
    }

    var body: some View {
        Form {
            Text("Activity Planner")
                .font(.title2.bold())
                .accessibilityIdentifier(AccessibilityID.calendarTitle)
            Section("Calendars") {
                Button("Connect calendars") { Task { await planner.connect() } }
                    .accessibilityIdentifier(AccessibilityID.calendarConnect)
                ForEach(planner.calendars, id: \.calendarIdentifier) { calendar in
                    Toggle(calendar.title, isOn: Binding(
                        get: { planner.selected.contains(calendar.calendarIdentifier) },
                        set: { selected in
                            if selected {
                                planner.selected.insert(calendar.calendarIdentifier)
                            } else {
                                planner.selected.remove(calendar.calendarIdentifier)
                            }
                            planner.suggestion = nil
                        }
                    ))
                }
                Text(planner.message)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.calendarStatus)
            }
            Section("Find a time") {
                Picker("Activity", selection: $activity) {
                    Text("Gym").tag("Gym")
                    Text("Walk").tag("Walk")
                }
                .accessibilityIdentifier(AccessibilityID.calendarActivity)
                DatePicker("From", selection: $start)
                    .accessibilityIdentifier(AccessibilityID.calendarStart)
                DatePicker("Until", selection: $end)
                    .accessibilityIdentifier(AccessibilityID.calendarEnd)
                Button("Find a window") {
                    planner.find(start: start, end: end, duration: activity == "Gym" ? 3600 : 1800)
                }
                .accessibilityIdentifier(AccessibilityID.calendarFind)
                if let slot = planner.suggestion {
                    Text(suggestionLabel(slot))
                        .accessibilityIdentifier(AccessibilityID.calendarSuggestion)
                    Text(slot.start, format: .dateTime)
                    Text(slot.end, format: .dateTime)
                    Button("Save plan") { planner.save(activity: activity) }
                        .accessibilityIdentifier(AccessibilityID.calendarSave)
                }
            }
            Section("Local plans") {
                if planner.plans.isEmpty {
                    Text("No plans yet.").foregroundStyle(.secondary)
                }
                ForEach(planner.plans) { plan in
                    VStack(alignment: .leading) {
                        Text(plan.activity)
                        Text(plan.start, format: .dateTime)
                        Text("\(Int(plan.duration / 60)) min")
                            .foregroundStyle(.secondary)
                    }
                    Button("Delete plan", role: .destructive) { planner.delete(plan) }
                        .accessibilityIdentifier(AccessibilityID.calendarDelete)
                }
                if planner.deletedPlan != nil {
                    Button("Undo delete") { planner.undoDelete() }
                        .accessibilityIdentifier(AccessibilityID.calendarUndo)
                }
            }
        }
        .onChange(of: start) { planner.suggestion = nil }
        .onChange(of: end) { planner.suggestion = nil }
        .onChange(of: activity) { planner.suggestion = nil }
        .navigationTitle("Plan activity")
    }

    private func suggestionLabel(_ slot: DateInterval) -> String {
        if slot.duration != 900 {
            return "Suggested window"
        }
        return activity == "Gym" ? "15-minute Minimum Viable Session" : "15-minute walk"
    }
}
