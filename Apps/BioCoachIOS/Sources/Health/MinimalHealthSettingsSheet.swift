import BioCoachSync
import SwiftUI

/// Compact settings sheet for HealthKit, Apple Calendar, Fitatu CSV import, and Sensory Safe Mode.
struct MinimalHealthSettingsSheet: View {
    @Bindable var health: HealthStore
    let measurements: MeasurementCheckInStore
    @Binding var sensorySafeMode: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var calendarStatusText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Sources") {
                    Button("Connect / Sync Apple Health") {
                        Task {
                            do {
                                try await health.requestAuthorization()
                                if
                                    health.authStatus.canQueryHealthData,
                                    health.sourceConnections.shouldFetchAppleHealth
                                {
                                    await measurements.syncWeighIns(
                                        from: health.dataSource,
                                        through: health.now()
                                    )
                                }
                            } catch {
                                health.bannerMessage = "Apple Health sync unavailable."
                            }
                        }
                    }
                    Button("Connect Apple Calendar for Coach") {
                        Task {
                            do {
                                let granted = try await EventKitCalendarDataSource().requestAccess()
                                calendarStatusText = granted
                                    ? "Apple Calendar connected."
                                    : "Calendar permission was denied."
                            } catch {
                                calendarStatusText = "Apple Calendar unavailable."
                            }
                        }
                    }
                    if let calendarStatusText {
                        Text(calendarStatusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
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
