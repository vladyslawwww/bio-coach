import BioCoachDomain
import BioCoachPersistence
import SwiftUI

private struct HealthDataDiagnosticsPayload: Codable {
    let generatedAt: Date
    let authorizationStatus: String
    let appleHealthSnapshots: [DailyHealthSnapshot]
    let fitatuImportedSnapshots: [DailyHealthSnapshot]
    let mergedDailySnapshots: [DailyHealthSnapshot]
    let localWorkoutSessions: [WorkoutSession]
}

struct DataDiagnosticsView: View {
    let store: HealthStore
    let workouts: [WorkoutSession]
    @Environment(\.dismiss) private var dismiss
    @State private var isRefreshing = false
    @AppStorage(RecoveryReminderNotificationController.discreetPreviewPreferenceKey)
    private var discreetRecoveryPreviews = false
    @AppStorage(RecoveryReminderNotificationController.enabledPreferenceKey)
    private var recoveryRemindersEnabled = false
    @AppStorage(RecoveryReminderNotificationController.quietStartPreferenceKey)
    private var quietStartHour = 22
    @AppStorage(RecoveryReminderNotificationController.quietEndPreferenceKey)
    private var quietEndHour = 7
    @State private var reminderSettingsMessage: String?

    private var appleHealthSnapshots: [DailyHealthSnapshot] {
        Array(store.importedByDayId.values).sorted { $0.day < $1.day }
    }

    private var fitatuSnapshots: [DailyHealthSnapshot] {
        store.csvSnapshots.sorted { $0.day < $1.day }
    }

    private var workoutSessions: [WorkoutSession] {
        workouts.sorted { $0.startedAt < $1.startedAt }
    }

    private var payload: HealthDataDiagnosticsPayload {
        HealthDataDiagnosticsPayload(
            generatedAt: store.now(),
            authorizationStatus: store.authStatus.rawValue,
            appleHealthSnapshots: appleHealthSnapshots,
            fitatuImportedSnapshots: store.csvSnapshots.sorted { $0.day < $1.day },
            mergedDailySnapshots: store.snapshots.sorted { $0.day < $1.day },
            localWorkoutSessions: workouts.sorted { $0.startedAt < $1.startedAt }
        )
    }

    private var exportText: String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(payload)
            guard let text = String(bytes: data, encoding: .utf8) else {
                return "{}"
            }
            return text
        } catch {
            return "{}"
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Privacy") {
                    Text(
                        "This view reads data already stored or authorized on this device. "
                            + "Nothing is uploaded automatically."
                    )
                    .foregroundStyle(.secondary)
                }
                Section("Reminders") {
                    Toggle("Same-day recovery reminders", isOn: $recoveryRemindersEnabled)
                        .accessibilityIdentifier(AccessibilityID.recoveryRemindersEnabled)
                        .onChange(of: recoveryRemindersEnabled) { _, enabled in
                            Task { await updateReminderAuthorization(enabled: enabled) }
                        }
                    Picker("Quiet hours begin", selection: $quietStartHour) {
                        ForEach(0 ..< 24, id: \.self) { hour in
                            Text("\(hour):00").tag(hour)
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.recoveryQuietStart)
                    Picker("Quiet hours end", selection: $quietEndHour) {
                        ForEach(0 ..< 24, id: \.self) { hour in
                            Text("\(hour):00").tag(hour)
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.recoveryQuietEnd)
                    Toggle("Discreet recovery previews", isOn: $discreetRecoveryPreviews)
                        .accessibilityIdentifier(AccessibilityID.recoveryDiscreetPreview)
                    Text("Discreet previews hide action and health details on the Lock Screen.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let reminderSettingsMessage {
                        Text(reminderSettingsMessage).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Data Sources") {
                    LabeledContent("Apple Health authorization", value: store.authStatus.rawValue)
                    LabeledContent("Apple Health snapshots", value: "\(appleHealthSnapshots.count)")
                    LabeledContent("Fitatu imported snapshots", value: "\(store.csvSnapshots.count)")
                    LabeledContent("Merged daily snapshots", value: "\(store.snapshots.count)")
                    LabeledContent("Local Watch/manual workouts", value: "\(workouts.count)")
                }
                Section("Fitatu") {
                    if store.csvSnapshots.isEmpty {
                        Text("No Fitatu CSV import is stored.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(fitatuSnapshots, id: \.id) { snapshot in
                            fitatuRow(snapshot)
                        }
                    }
                }
                Section("Apple Health") {
                    if appleHealthSnapshots.isEmpty {
                        Text("No Apple Health snapshots are loaded.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(appleHealthSnapshots, id: \.id) { snapshot in
                            healthRow(snapshot)
                        }
                    }
                }
                Section("Workouts") {
                    if workouts.isEmpty {
                        Text("No local workout sessions are stored.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(workoutSessions, id: \.id) { workout in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(workout.startedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.headline)
                                Text(
                                    "\(workout.source.rawValue) · "
                                        + "\(workout.durationMinutes) min · "
                                        + "\(workout.sets.count) sets"
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Your Export") {
                    ShareLink("Share Diagnostic JSON", item: exportText)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier(AccessibilityID.healthShareDiagnostics)
                    Text("Sharing is always initiated by you and may disclose health data.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Data Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Refresh") {
                        isRefreshing = true
                        Task {
                            await store.reload()
                            await store.loadFitatuHistory()
                            isRefreshing = false
                        }
                    }
                    .disabled(isRefreshing)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.healthCloseDiagnostics)
                }
            }
            .task {
                await store.reload()
                await store.loadFitatuHistory()
            }
        }
    }

    @MainActor
    private func updateReminderAuthorization(enabled: Bool) async {
        guard enabled else {
            NotificationCenter.default.post(name: .bioCoachRecoveryReminderSettingsChanged, object: nil)
            return
        }
        do {
            let granted = try await RecoveryReminderNotificationController.shared.requestAuthorization()
            if !granted {
                recoveryRemindersEnabled = false
                reminderSettingsMessage = "Notifications are off. Reminders stay optional."
            } else {
                reminderSettingsMessage = "Same-day reminders are enabled."
            }
            NotificationCenter.default.post(name: .bioCoachRecoveryReminderSettingsChanged, object: nil)
        } catch {
            recoveryRemindersEnabled = false
            reminderSettingsMessage = "Could not update notification permission."
        }
    }

    private func fitatuRow(_ snapshot: DailyHealthSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(snapshot.day.formatted(date: .abbreviated, time: .omitted))
                .font(.headline)
            if let nutrition = snapshot.nutrition {
                Text(
                    "\(nutrition.caloriesKcal) kcal · "
                        + "\(Int(nutrition.proteinGrams)) g protein · "
                        + "\(Int(nutrition.carbsGrams)) g carbs · "
                        + "\(Int(nutrition.fatGrams)) g fat"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func healthRow(_ snapshot: DailyHealthSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(snapshot.day.formatted(date: .abbreviated, time: .omitted))
                .font(.headline)
            Text(
                "Steps \(snapshot.measuredSteps.map(String.init) ?? "—") · "
                    + "Active energy \(snapshot.measuredActiveEnergyKcal.map(String.init) ?? "—") kcal · "
                    + "Workouts \(snapshot.workouts.count)"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            if let sleep = snapshot.sleep {
                Text(
                    "Sleep \(String(format: "%.1f", sleep.durationHours)) h · "
                        + "Bedtime \(String(format: "%.1f", sleep.bedtimeHour24))"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}
