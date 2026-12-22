import BioCoachDomain
import SwiftUI

extension DataDiagnosticsView {
    var reminderSection: some View {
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
    }

    var fitatuSection: some View {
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
    }

    var healthSection: some View {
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
    }
}
