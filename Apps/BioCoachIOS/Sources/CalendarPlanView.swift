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
                if !planner.deletedPlans.isEmpty {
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
