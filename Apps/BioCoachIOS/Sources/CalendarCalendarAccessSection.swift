import BioCoachDomain
import BioCoachPersistence
import SwiftUI

struct CalendarCalendarAccessSection: View {
    @ObservedObject var planner: CalendarPlanner
    let start: Date
    let end: Date
    let starterWeek: StarterWeek?

    var body: some View {
        Section("Calendars") {
            Button("Connect calendars") {
                Task { await planner.connect(availability: DateInterval(start: start, end: end)) }
            }
            .accessibilityIdentifier(AccessibilityID.calendarConnect)
            ForEach(planner.calendars) { calendar in
                Toggle(calendar.title, isOn: selectionBinding(for: calendar.id))
            }
            if !planner.writableCalendars.isEmpty {
                Picker("Target calendar for Bio-Coach events", selection: $planner.targetCalendarId) {
                    Text("Local only (no export)").tag(String?.none)
                    ForEach(planner.writableCalendars) { calendar in
                        Text(calendar.title).tag(Optional(calendar.id))
                    }
                }
                .accessibilityIdentifier(AccessibilityID.calendarTarget)
            }
            if planner.canUndoStarterWeek, let starterWeek {
                Button("Undo starter-week calendar reservations", role: .destructive) {
                    Task { await planner.undoStarterWeek(starterWeek) }
                }
                .accessibilityIdentifier(AccessibilityID.calendarUndoStarterWeek)
            }
            if planner.canRetryStarterWeek, let starterWeek, let calendarId = planner.targetCalendarId {
                Button("Retry starter-week reservations") {
                    Task { await planner.reserveStarterWeek(starterWeek, in: calendarId) }
                }
                .accessibilityIdentifier(AccessibilityID.calendarRetryStarterWeek)
            }
            Text(planner.message)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.calendarStatus)
        }
    }

    private func selectionBinding(for calendarId: String) -> Binding<Bool> {
        Binding(
            get: { planner.selected.contains(calendarId) },
            set: { isSelected in
                if isSelected {
                    planner.selected.insert(calendarId)
                } else {
                    planner.selected.remove(calendarId)
                }
                planner.clearSuggestion()
            }
        )
    }
}
