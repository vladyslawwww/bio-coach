import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension AccessibilityID {
    static let calendarTitle = "biocoach.calendar.title"
    static let calendarConnect = "biocoach.calendar.connect"
    static let calendarFind = "biocoach.calendar.find"
    static let calendarSave = "biocoach.calendar.save"
    static let calendarDelete = "biocoach.calendar.delete"
    static let calendarUndo = "biocoach.calendar.undo"
    static let calendarUndoStarterWeek = "biocoach.calendar.undoStarterWeek"
    static let calendarRetryStarterWeek = "biocoach.calendar.retryStarterWeek"
    static let calendarTarget = "biocoach.calendar.target"
    static let calendarStatus = "biocoach.calendar.status"
    static let calendarSuggestion = "biocoach.calendar.suggestion"
    static let calendarActivity = "biocoach.calendar.activity"
    static let calendarStart = "biocoach.calendar.start"
    static let calendarEnd = "biocoach.calendar.end"
    static let calendarRecovery = "biocoach.calendar.recovery"
    static let calendarRecoveryShorter = "biocoach.calendar.recovery.shorter"
    static let calendarRecoveryLater = "biocoach.calendar.recovery.later"
    static let calendarRecoveryRest = "biocoach.calendar.recovery.rest"
    static let calendarSkipped = "biocoach.calendar.skipped"
    static let calendarDeletionConfirm = "biocoach.calendar.deletion.confirm"
    static let calendarDeletionKeep = "biocoach.calendar.deletion.keep"
    static let calendarOverlap = "biocoach.calendar.overlap"
    static let calendarOverlapAlternative = "biocoach.calendar.overlap.alternative"
    static let planChangeReason = "biocoach.planChange.reason"
    static let planChangeUndo = "biocoach.planChange.undo"
    static let planChangeEarlier = "biocoach.planChange.earlier"
}

struct CalendarPlanView: View {
    @StateObject private var planner: CalendarPlanner
    private let workouts: [WorkoutSession]
    private let starterWeek: StarterWeek?
    private let onOpenTraining: () -> Void
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(4 * 3600)
    @State private var activity: PlannedActivityKind = .gym

    init(
        persists: Bool = true,
        startsOffline: Bool = false,
        workouts: [WorkoutSession] = [],
        starterWeek: StarterWeek? = nil,
        repository: (any ActivityPlanStoring)? = nil,
        initialPlans: [PlannedActivityBlock] = [],
        calendarSource: (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)? = nil,
        onOpenTraining: @escaping () -> Void = {}
    ) {
        self.workouts = workouts
        self.starterWeek = starterWeek
        self.onOpenTraining = onOpenTraining
        _planner = StateObject(wrappedValue: CalendarPlanner(
            persists: persists,
            startsOffline: startsOffline,
            repository: repository,
            initialPlans: initialPlans,
            starterWeek: starterWeek,
            source: calendarSource
        ))
    }

    var body: some View {
        Form {
            Text("Activity Planner")
                .font(.title2.bold())
                .accessibilityIdentifier(AccessibilityID.calendarTitle)
            if let starterWeek {
                StarterWeekSection(week: starterWeek, showsAllSessions: true, onOpenWorkout: onOpenTraining)
            }
            calendarsSection
            findWindowSection
            CalendarPlanListSection(
                planner: planner,
                availability: DateInterval(start: start, end: end),
                workouts: workouts
            )
            if !planner.changes.isEmpty {
                Section("Latest plan change") {
                    ActivityPlanChangeSummary(
                        changes: planner.changes,
                        canUndoLatest: planner.canUndoLatestChange
                    ) { change in
                        Task { await planner.undoRecovery(change) }
                    }
                }
            }
            PlanAdherenceSection(plans: planner.plans, workouts: workouts)
        }
        .onChange(of: start) { planner.clearSuggestion() }
        .onChange(of: end) { planner.clearSuggestion() }
        .onChange(of: activity) { planner.clearSuggestion() }
        .onChange(of: planner.targetCalendarId) { _, calendarId in
            guard let calendarId, let starterWeek else { return }
            Task { await planner.reserveStarterWeek(starterWeek, in: calendarId) }
        }
        .confirmationDialog(
            "Did you delete this workout from Calendar?",
            isPresented: Binding(
                get: { planner.pendingDeletionConfirmation != nil },
                set: { isPresented in
                    if !isPresented {
                        planner.keepUnresolvedCalendarPlan()
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            if let plan = planner.pendingDeletionConfirmation {
                Button("Record skip", role: .destructive) {
                    Task { await planner.confirmExternalDeletion(plan) }
                }
                .accessibilityIdentifier(AccessibilityID.calendarDeletionConfirm)
            }
            Button("Keep plan and recheck later", role: .cancel) {
                planner.keepUnresolvedCalendarPlan()
            }
            .accessibilityIdentifier(AccessibilityID.calendarDeletionKeep)
        } message: {
            Text(
                "Bio-Coach could not find the linked workout after checking accessible calendars. "
                    + "Confirm only if you deleted it."
            )
        }
        .navigationTitle("Plan activity")
        .task { await planner.load() }
    }

    private var calendarsSection: some View {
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
                let duration: TimeInterval = activity == .gym ? 3600 : 1800
                Task { await planner.find(start: start, end: end, duration: duration) }
            }
            .accessibilityIdentifier(AccessibilityID.calendarFind)
            if let slot = planner.suggestion {
                suggestionControls(slot)
            }
        }
    }

    @ViewBuilder
    private func suggestionControls(_ slot: DateInterval) -> some View {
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

    private func suggestionLabel(_ slot: DateInterval) -> String {
        if slot.duration != 900 {
            return "Suggested window"
        }
        return activity == .gym ? "15-minute Minimum Viable Session" : "15-minute walk"
    }
}
