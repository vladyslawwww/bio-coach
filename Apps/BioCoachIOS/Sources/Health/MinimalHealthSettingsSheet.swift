import SwiftUI

/// Compact settings sheet for HealthKit sync, Fitatu CSV import, and Sensory Safe Mode.
struct MinimalHealthSettingsSheet: View {
    @Bindable var health: HealthStore
    @Binding var sensorySafeMode: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Sources") {
                    Button("Connect / Sync Apple Health") {
                        Task {
                            do {
                                try await health.requestAuthorization()
                            } catch {
                                health.bannerMessage = "Apple Health sync unavailable."
                            }
                        }
                    }
                    NavigationLink("Import Fitatu CSV") {
                        FitatuImportView(
                            onImport: { days in try await health.importFitatuDays(days) },
                            onUndoLastImport: { _ in try await health.undoFitatuImport() }
                        )
                    }
                }
                Section("Preferences") {
                    Toggle("Sensory Safe Mode", isOn: $sensorySafeMode)
                        .accessibilityIdentifier(AccessibilityID.settingsSensorySafeMode)
                }
            }
            .navigationTitle("Health Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.healthSettingsDoneButton)
                }
            }
        }
    }
}
