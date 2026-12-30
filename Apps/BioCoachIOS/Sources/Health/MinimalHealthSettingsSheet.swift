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
                    appleHealthButton
                    if health.canRefreshAppleHealth {
                        Button("Allow more Apple Health data for Coach") {
                            Task { await authorizeCoachHealth() }
                        }
                    }
                    calendarButton
                    calendarStatus
                    fitatuLink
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

    private var appleHealthButton: some View {
        Button("Connect / Sync Apple Health") {
            Task { await connectAppleHealth() }
        }
    }

    private var calendarButton: some View {
        Button("Connect Apple Calendar for Coach") {
            Task { await connectCalendar() }
        }
    }

    @ViewBuilder
    private var calendarStatus: some View {
        if let calendarStatusText {
            Text(calendarStatusText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var fitatuLink: some View {
        NavigationLink("Import Fitatu CSV") {
            FitatuImportView(
                onImport: { days in try await health.importFitatuDays(days) },
                onUndoLastImport: { _ in try await health.undoFitatuImport() }
            )
        }
    }

    private func connectAppleHealth() async {
        do {
            try await health.requestAuthorization()
            guard
                health.authStatus.canQueryHealthData,
                health.sourceConnections.shouldFetchAppleHealth else { return }
            await measurements.syncWeighIns(from: health.dataSource, through: health.now()) {
                health.sourceConnections.shouldFetchAppleHealth
            }
        } catch {
            health.bannerMessage = "Apple Health sync unavailable."
        }
    }

    private func authorizeCoachHealth() async {
        guard let source = health.dataSource as? AppleHealthKitDataSource else { return }
        do {
            try await source.requestCoachHealthAuthorization()
        } catch {
            health.bannerMessage = "Could not request more Apple Health data for Coach."
        }
    }

    private func connectCalendar() async {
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
