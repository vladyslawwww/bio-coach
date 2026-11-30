import BioCoachAnalytics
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
    static let calendarScheduleMovement = "biocoach.calendar.scheduleMovement"
    static let calendarPlannedWalk = "biocoach.calendar.planned.walk"
    static let calendarPlannedStandingBreak = "biocoach.calendar.planned.standingBreak"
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
    static let protectWindDown = "biocoach.calendar.protectWindDown"
}

struct CalendarPlanView: View {
    @StateObject private var planner: CalendarPlanner
    private let workouts: [WorkoutSession]
    private let starterWeek: StarterWeek?
    private let sleep: SleepRecord?
    private let sleepEvidenceDay: Date?
    private let onOpenTraining: () -> Void
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(4 * 3600)
    @State private var activity: PlannedActivityKind = .gym
    @AppStorage("biocoach.calendar.workdayStartMinute") private var workdayStartMinute = 540
    @AppStorage("biocoach.calendar.workdayEndMinute") private var workdayEndMinute = 1020

    init(
        persists: Bool = true,
        startsOffline: Bool = false,
        workouts: [WorkoutSession] = [],
        starterWeek: StarterWeek? = nil,
        repository: (any ActivityPlanStoring)? = nil,
        initialPlans: [PlannedActivityBlock] = [],
        calendarSource: (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)? = nil,
        selectedCalendarIds: Set<String> = [],
        initialTargetCalendarId: String? = nil,
        sleep: SleepRecord? = nil,
        sleepEvidenceDay: Date? = nil,
        onOpenTraining: @escaping () -> Void = {}
    ) {
        self.workouts = workouts
        self.starterWeek = starterWeek
        self.sleep = sleep
        self.sleepEvidenceDay = sleepEvidenceDay
        self.onOpenTraining = onOpenTraining
        let planner = CalendarPlanner(
            persists: persists,
            startsOffline: startsOffline,
            repository: repository,
            initialPlans: initialPlans,
            starterWeek: starterWeek,
            source: calendarSource
        )
        planner.selected = selectedCalendarIds
        planner.targetCalendarId = initialTargetCalendarId
        _planner = StateObject(wrappedValue: planner)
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
            if
                let sleep, sleep.durationHours < SleepWindDownPlanner.defaultSleepGoalHours,
                let sleepEvidenceDay
            {
                Section("Recovery") {
                    Button("Protect next wind-down") {
                        let start = sleepEvidenceDay.addingTimeInterval(sleep.bedtimeHour24 * 3600)
                        let windDown = DateInterval(start: start, duration: 1800)
                        Task { await planner.protectWindDown(sleep: sleep, during: windDown) }
                    }
                    .accessibilityIdentifier(AccessibilityID.protectWindDown)
                    Text("One short night is a cue to protect sleep. Your prescribed workout stays planned.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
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
        .onChange(of: start) { _, value in workdayStartMinute = Self.minutesSinceMidnight(value) }
        .onChange(of: end) { _, value in workdayEndMinute = Self.minutesSinceMidnight(value) }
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
        .onAppear(perform: applySavedWorkHours)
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
        Section("Work hours and movement") {
            Picker("Activity", selection: $activity) {
                Text("Gym").tag(PlannedActivityKind.gym)
                Text("Walk").tag(PlannedActivityKind.walk)
                Text("Standing break").tag(PlannedActivityKind.standingBreak)
            }
            .accessibilityIdentifier(AccessibilityID.calendarActivity)
            DatePicker("Workday starts", selection: $start, displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier(AccessibilityID.calendarStart)
            DatePicker("Workday ends", selection: $end, displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier(AccessibilityID.calendarEnd)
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
                .foregroundStyle(.secondary)
            Button("Find a window") {
                let duration: TimeInterval = switch activity {
                case .gym: 3600
                case .walk: 1800
                case .standingBreak: 300
                case .minimumViableSession: 900
                }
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
        if activity == .gym {
            return "15-minute Minimum Viable Session"
        }
        return "15-minute \(activity.displayLabel.lowercased())"
    }

    private func applySavedWorkHours() {
        start = Self.date(workdayStartMinute, on: start)
        end = Self.date(workdayEndMinute, on: end)
    }

    private static func minutesSinceMidnight(_ date: Date) -> Int {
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
        case .walk: "Walk"
        case .standingBreak: "Standing break"
        case .minimumViableSession: "Minimum Viable Session"
        }
    }
}
