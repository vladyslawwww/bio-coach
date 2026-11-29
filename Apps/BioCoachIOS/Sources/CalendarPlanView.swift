import BioCoachDomain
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
    private let workouts: [WorkoutSession]
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(4 * 3600)
    @State private var activity: PlannedActivityKind = .gym

    init(persists: Bool = true, startsOffline: Bool = false, workouts: [WorkoutSession] = []) {
        self.workouts = workouts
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
            calendarsSection
            findWindowSection
            plansSection
            PlanAdherenceSection(plans: planner.plans, workouts: workouts)
        }
        .onChange(of: start) { planner.clearSuggestion() }
        .onChange(of: end) { planner.clearSuggestion() }
        .onChange(of: activity) { planner.clearSuggestion() }
        .navigationTitle("Plan activity")
        .task { await planner.load() }
    }

    private var calendarsSection: some View {
        Section("Calendars") {
            Button("Connect calendars") { Task { await planner.connect() } }
                .accessibilityIdentifier(AccessibilityID.calendarConnect)
            ForEach(planner.calendars) { calendar in
                Toggle(calendar.title, isOn: Binding(
                    get: { planner.selected.contains(calendar.id) },
                    set: { selected in
                        if selected {
                            planner.selected.insert(calendar.id)
                        } else {
                            planner.selected.remove(calendar.id)
                        }
                        planner.clearSuggestion()
                    }
                ))
            }
            if !planner.writableCalendars.isEmpty {
                Picker("Target calendar for Bio-Coach events", selection: $planner.targetCalendarId) {
                    Text("Local only (no export)").tag(String?.none)
                    ForEach(planner.writableCalendars) { calendar in
                        Text(calendar.title).tag(Optional(calendar.id))
                    }
                }
            }
            Text(planner.message)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.calendarStatus)
        }
    }

    private var findWindowSection: some View {
        Section("Find a time") {
            Picker("Activity", selection: $activity) {
                Text("Gym").tag(PlannedActivityKind.gym)
                Text("Walk").tag(PlannedActivityKind.walk)
            }
            .accessibilityIdentifier(AccessibilityID.calendarActivity)
            DatePicker("From", selection: $start)
                .accessibilityIdentifier(AccessibilityID.calendarStart)
            DatePicker("Until", selection: $end)
                .accessibilityIdentifier(AccessibilityID.calendarEnd)
            Button("Find a window") {
                Task {
                    await planner.find(start: start, end: end, duration: activity == .gym ? 3600 : 1800)
                }
            }
            .accessibilityIdentifier(AccessibilityID.calendarFind)
            if let slot = planner.suggestion {
                Text(suggestionLabel(slot))
                    .accessibilityIdentifier(AccessibilityID.calendarSuggestion)
                Text(slot.start, format: .dateTime)
                Text(slot.end, format: .dateTime)
                Button("Save plan") { Task { await planner.save(activity: activity) } }
                    .accessibilityIdentifier(AccessibilityID.calendarSave)
                if planner.targetCalendarId != nil {
                    Button("Save and add to calendar") {
                        Task { await planner.save(activity: activity, exportToCalendar: true) }
                    }
                }
            }
        }
    }

    private var plansSection: some View {
        Section("Planned blocks") {
            if planner.plans.isEmpty {
                Text("No plans yet.").foregroundStyle(.secondary)
            }
            ForEach(planner.plans) { plan in
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.activityKind.displayName).font(.headline)
                    Text(plan.startDate, format: .dateTime)
                    Text(planSubtitle(plan)).foregroundStyle(.secondary)
                }
                if plan.activityKind == .gym {
                    Button("Convert to 15-min MVS") {
                        Task { await planner.convertToMVS(plan) }
                    }
                }
                Button("Move +30 min") {
                    Task { await planner.reschedule(plan, by: 1800) }
                }
                Button("Delete plan", role: .destructive) { Task { await planner.delete(plan) } }
                    .accessibilityIdentifier(AccessibilityID.calendarDelete)
            }
            if !planner.deletedPlans.isEmpty {
                Button("Undo delete") { Task { await planner.undoDelete() } }
                    .accessibilityIdentifier(AccessibilityID.calendarUndo)
            }
        }
    }

    private func planSubtitle(_ plan: PlannedActivityBlock) -> String {
        let base = "\(plan.durationMinutes) min"
        return plan.calendarEventId == nil ? "\(base) · Local" : "\(base) · Calendar event"
    }

    private func suggestionLabel(_ slot: DateInterval) -> String {
        if slot.duration != 900 {
            return "Suggested window"
        }
        return activity == .gym ? "15-minute Minimum Viable Session" : "15-minute walk"
    }
}

private extension PlannedActivityKind {
    var displayName: String {
        switch self {
        case .gym: "Gym"
        case .walk: "Walk"
        case .minimumViableSession: "Minimum Viable Session"
        }
    }
}
