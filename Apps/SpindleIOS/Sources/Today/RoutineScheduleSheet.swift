import SpindleDomain
import SwiftUI

/// Compact offline sheet to edit Morning/Daytime/Evening routine windows, item cadences, and pillar goals.
struct RoutineScheduleSheet: View {
    @Bindable var dailyRoutine: DailyRoutineStore
    @AppStorage(RoutineReminderScheduler.enabledKey) private var notificationsEnabled = false
    @Environment(\.dismiss) private var dismiss

    @State private var morningHour: Int = 5
    @State private var daytimeHour: Int = 12
    @State private var eveningHour: Int = 18
    @State private var measurementCadenceDays: Int = 14
    @State private var preferredMVSMinutes: Int = 30
    @State private var dailyStepGoal: Int = 8000
    @State private var sleepHoursTenths: Int = 70
    @State private var weeklyWorkoutTarget: Int = 4
    @State private var itemEnabled: [String: Bool] = [:]
    @State private var itemSlot: [String: RoutineSlot] = [:]
    @State private var itemCadenceDays: [String: Int] = [:]
    @State private var errorNotice: String?

    var body: some View {
        NavigationStack {
            SpindleForm {
                if let errorNotice {
                    Text(errorNotice)
                        .font(.footnote)
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
                remindersSection
                windowsSection
                cadenceSection
                itemsSection
                pillarGoalsSection
                resetSection
            }
            .navigationTitle("Daily list")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: saveAndDismiss)
                        .accessibilityIdentifier(AccessibilityID.routineSettingsDone)
                }
            }
            .onAppear(perform: loadFromStore)
        }
    }

    private var windowsSection: some View {
        Section("Time-of-day windows") {
            Stepper("Morning starts: \(morningHour):00", value: $morningHour, in: 0 ... 10)
            Stepper(
                "Daytime starts: \(daytimeHour):00",
                value: $daytimeHour,
                in: max(10, morningHour + 1) ... 16
            )
            Stepper(
                "Evening starts: \(eveningHour):00",
                value: $eveningHour,
                in: max(16, daytimeHour + 1) ... 23
            )
        }
    }

    private var cadenceSection: some View {
        Section("Rhythm") {
            Picker("Body measurements", selection: $measurementCadenceDays) {
                Text("Weekly (7 days)").tag(7)
                Text("Every 2 weeks (14 days)").tag(14)
                Text("Every 3 weeks (21 days)").tag(21)
                Text("Monthly (30 days)").tag(30)
            }
            Stepper(
                "Short session: \(preferredMVSMinutes) min",
                value: $preferredMVSMinutes,
                in: 10 ... 120,
                step: 5
            )
        }
    }

    private var itemsSection: some View {
        Section("Routine checklist items") {
            ForEach(dailyRoutine.archive.config.items) { item in
                HStack {
                    Toggle(
                        item.title,
                        isOn: Binding(
                            get: { itemEnabled[item.id] ?? item.isEnabled },
                            set: { itemEnabled[item.id] = $0 }
                        )
                    )
                }
                Picker(
                    "\(item.title) window",
                    selection: Binding(
                        get: { itemSlot[item.id] ?? item.slot },
                        set: { itemSlot[item.id] = $0 }
                    )
                ) {
                    ForEach(RoutineSlot.allCases) { slot in
                        Text(slot.title).tag(slot)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var pillarGoalsSection: some View {
        Section("Pillar calendar targets") {
            Stepper("Daily steps: \(dailyStepGoal)", value: $dailyStepGoal, in: 2000 ... 25000, step: 500)
            Stepper(
                String(format: "Sleep goal: %.1f h", Double(sleepHoursTenths) / 10.0),
                value: $sleepHoursTenths,
                in: 50 ... 105,
                step: 5
            )
            Stepper("Weekly workouts: \(weeklyWorkoutTarget)", value: $weeklyWorkoutTarget, in: 1 ... 7)
        }
    }

    private var remindersSection: some View {
        Section {
            Toggle("Remind me", isOn: Binding(
                get: { notificationsEnabled },
                set: { enabled in
                    Task {
                        if await RoutineReminderScheduler.setEnabled(enabled) == false {
                            errorNotice = "Allow Spindle notifications in iOS Settings."
                        }
                    }
                }
            ))
        } footer: {
            Text("At \(morningHour):00 and \(eveningHour):00, and on measuring days. "
                + "Nothing comes when that part of the list is done.")
        }
    }

    private var resetSection: some View {
        Section {
            Button("Reset to defaults") {
                applyDraft(from: .standard)
            }
        }
    }

    private func loadFromStore() {
        applyDraft(from: dailyRoutine.archive.config)
    }

    private func applyDraft(from cfg: DailyRoutineConfig) {
        morningHour = cfg.morningStartHour
        daytimeHour = cfg.daytimeStartHour
        eveningHour = cfg.eveningStartHour
        measurementCadenceDays = cfg.measurementCadenceDays
        preferredMVSMinutes = cfg.preferredMVSMinutes
        dailyStepGoal = cfg.pillarThresholds.dailyStepGoal
        sleepHoursTenths = Int((cfg.pillarThresholds.sleepHoursGoal * 10).rounded())
        weeklyWorkoutTarget = cfg.pillarThresholds.weeklyWorkoutTarget
        itemEnabled = Dictionary(
            cfg.items.map { ($0.id, $0.isEnabled) },
            uniquingKeysWith: { first, _ in first }
        )
        itemSlot = Dictionary(
            cfg.items.map { ($0.id, $0.slot) },
            uniquingKeysWith: { first, _ in first }
        )
        itemCadenceDays = Dictionary(
            cfg.items.map { ($0.id, $0.cadenceDays) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private func saveAndDismiss() {
        let cfg = dailyRoutine.archive.config
        do {
            let thresholds = try PillarGoalThresholds(
                dailyStepGoal: dailyStepGoal,
                sleepHoursGoal: Double(sleepHoursTenths) / 10.0,
                proteinTargetRatio: cfg.pillarThresholds.proteinTargetRatio,
                hydrationTargetRatio: cfg.pillarThresholds.hydrationTargetRatio,
                weeklyWorkoutTarget: weeklyWorkoutTarget,
                minimumStrengthWorkingSets: cfg.pillarThresholds.minimumStrengthWorkingSets
            )
            let updatedItems = try cfg.items.map { item -> RoutineItem in
                let cadence = item.kind == .bodyMeasurements
                    ? measurementCadenceDays
                    : (itemCadenceDays[item.id] ?? item.cadenceDays)
                return try RoutineItem(
                    id: item.id,
                    kind: item.kind,
                    title: item.title,
                    slot: itemSlot[item.id] ?? item.slot,
                    cadenceDays: cadence,
                    isEnabled: itemEnabled[item.id] ?? item.isEnabled
                )
            }
            let nextConfig = try DailyRoutineConfig(
                morningStartHour: morningHour,
                daytimeStartHour: daytimeHour,
                eveningStartHour: eveningHour,
                items: updatedItems,
                pillarThresholds: thresholds,
                preferredMVSMinutes: preferredMVSMinutes
            )
            Task {
                if await dailyRoutine.saveConfig(nextConfig) {
                    dismiss()
                } else {
                    errorNotice = dailyRoutine.status
                }
            }
        } catch {
            errorNotice = "Check that Morning < Daytime < Evening hours and targets are valid."
        }
    }
}
