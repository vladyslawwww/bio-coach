import BioCoachPersistence
import BioCoachSync
import SwiftUI

/// Compact settings sheet for HealthKit, Apple Calendar, Fitatu CSV import, and Sensory Safe Mode.
struct MinimalHealthSettingsSheet: View {
    @AppStorage(AppleHealthWriteback.enabledKey) var writesLocalRecords = false
    @Bindable var health: HealthStore
    let measurements: MeasurementCheckInStore
    @Binding var sensorySafeMode: Bool
    let onOpenSetup: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State var calendarStatusText: String?
    @State private var showsSurvey = false

    var body: some View {
        NavigationStack {
            Form {
                NavigationLink("Nutrition Goals") { NutritionGoalsView(health: health) }
                Button("Setup & Reassessment", action: onOpenSetup)
                Button("Coach Profile & Survey") { showsSurvey = true }
                NavigationLink("Log Alcohol or Medication") { LifestyleLogView() }

                Section("Sources") {
                    appleHealthButton
                    Button(writesLocalRecords ? "Stop writing to Apple Health" :
                        "Write Bio-Coach logs to Apple Health")
                    {
                        Task { await toggleWriteback() }
                    }
                    additionalHealthAccess
                    calendarButton
                    calendarStatus
                    fitatuLink
                }
                Section("Preferences") {
                    Toggle("Sensory Safe Mode", isOn: $sensorySafeMode)
                        .accessibilityIdentifier(AccessibilityID.settingsSensorySafeMode)
                }
            }
            .sheet(isPresented: $showsSurvey) {
                CoachIntakeView(store: .local) { showsSurvey = false }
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

    @ViewBuilder
    var additionalHealthAccess: some View {
        if health.canRefreshAppleHealth {
            Button("Allow more Apple Health data for Coach") { Task { await authorizeCoachHealth() } }
            Button("Connect Apple Health clinical records") { Task { await authorizeClinicalRecords() } }
            if #available(iOS 26.0, *) {
                Button("Connect Apple Health medications") { Task { await authorizeMedications() } }
            }
        }
    }
}
