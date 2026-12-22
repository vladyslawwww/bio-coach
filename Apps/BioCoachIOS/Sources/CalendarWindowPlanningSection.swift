import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct CalendarWindowPlanningSection: View {
    let planner: CalendarPlanner
    @Binding var start: Date
    @Binding var end: Date
    @Binding var activity: PlannedActivityKind
    @AppStorage("biocoach.calendar.workdayStartMinute") private var workdayStartMinute = 540
    @AppStorage("biocoach.calendar.workdayEndMinute") private var workdayEndMinute = 1020
    @AppStorage("biocoach.calendar.conditioningApproved") private var conditioningApproved = false
    @AppStorage("biocoach.calendar.requestedActivityPriority") private var requestedActivityPriority = 0
    @AppStorage("biocoach.calendar.liftPriority") private var liftPriority = 2

    var body: some View {
        Section("Work hours and movement") {
            Picker("Activity", selection: $activity) {
                Text("Gym").tag(PlannedActivityKind.gym)
                if conditioningApproved {
                    Text("Conditioning").tag(PlannedActivityKind.conditioning)
                }
                Text("Walk").tag(PlannedActivityKind.walk)
                Text("Standing break").tag(PlannedActivityKind.standingBreak)
            }
            .accessibilityIdentifier(AccessibilityID.calendarActivity)
            DatePicker("Workday starts", selection: $start, displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier(AccessibilityID.calendarStart)
            DatePicker("Workday ends", selection: $end, displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier(AccessibilityID.calendarEnd)
            CoachPreferenceControls(repository: planner.preferenceRepository)
            Picker("Requested activity priority", selection: $requestedActivityPriority) {
                Text("On request").tag(0)
                Text("Balanced").tag(1)
                Text("High").tag(2)
            }
            .accessibilityIdentifier(AccessibilityID.requestedActivityPriority)
            Picker("Lift priority", selection: $liftPriority) {
                Text("On request").tag(0)
                Text("Balanced").tag(1)
                Text("High").tag(2)
            }
            .accessibilityIdentifier(AccessibilityID.liftPriority)
            Button("Schedule walk and standing break") {
                Task { await planner.scheduleMovementBreaks(in: DateInterval(start: start, end: end)) }
            }
            .disabled(
                planner.writableCalendars.isEmpty || planner.selected.isEmpty || planner
                    .targetCalendarId == nil
            )
            .accessibilityIdentifier(AccessibilityID.calendarScheduleMovement)
            Text("Standing breaks stay separate from your measured steps.")
                .font(.footnote)
            Button("Find a window") {
                let duration: TimeInterval = switch activity {
                case .gym: 3600
                case .conditioning: 1800
                case .walk: 1800
                case .standingBreak: 300
                case .minimumViableSession: 900
                case .custom: 1800
                }
                Task { await planner.find(start: start, end: end, duration: duration) }
            }
            .accessibilityIdentifier(AccessibilityID.calendarFind)
            if let slot = planner.suggestion {
                suggestionControls(slot)
            }
        }
        .onChange(of: start) { planner.clearSuggestion() }
        .onChange(of: end) { planner.clearSuggestion() }
        .onChange(of: activity) { planner.clearSuggestion() }
        .onChange(of: start) { _, value in workdayStartMinute = minutesSinceMidnight(value) }
        .onChange(of: end) { _, value in workdayEndMinute = minutesSinceMidnight(value) }
        .onAppear(perform: applySavedWorkHours)
    }

    @ViewBuilder
    private func suggestionControls(_ slot: DateInterval) -> some View {
        Text(suggestionLabel(slot))
            .accessibilityIdentifier(AccessibilityID.calendarSuggestion)
        Text(slot.start, format: .dateTime)
        Text(slot.end, format: .dateTime)
        Button("Save plan") {
            Task {
                await planner.save(
                    activity: activity,
                    requestedActivityPriority: requestedActivityPriority,
                    liftPriority: liftPriority
                )
            }
        }
        .accessibilityIdentifier(AccessibilityID.calendarSave)
        if planner.targetCalendarId != nil {
            Button("Save and add to calendar") {
                Task {
                    await planner.save(
                        activity: activity,
                        exportToCalendar: true,
                        requestedActivityPriority: requestedActivityPriority,
                        liftPriority: liftPriority
                    )
                }
            }
        }
    }

    private func suggestionLabel(_ slot: DateInterval) -> String {
        guard slot.duration == 900 else { return "Suggested window" }
        if activity == .gym {
            return "15-minute Minimum Viable Session"
        }
        return "15-minute \(activity.displayLabel.lowercased())"
    }

    private func applySavedWorkHours() {
        start = Self.date(workdayStartMinute, on: start)
        end = Self.date(workdayEndMinute, on: end)
    }

    private func minutesSinceMidnight(_ date: Date) -> Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private static func date(_ minutes: Int, on date: Date) -> Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        components.hour = minutes / 60
        components.minute = minutes % 60
        return Calendar.current.date(from: components) ?? date
    }
}

private extension PlannedActivityKind {
    var displayLabel: String {
        switch self {
        case .gym: "Gym"
        case .conditioning: "Conditioning"
        case .walk: "Walk"
        case .standingBreak: "Standing break"
        case .minimumViableSession: "Minimum Viable Session"
        case .custom: "Custom commitment"
        }
    }
}
