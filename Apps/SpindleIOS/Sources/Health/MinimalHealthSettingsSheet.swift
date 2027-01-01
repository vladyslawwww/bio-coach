import SpindlePersistence
import SpindleSync
import SwiftUI

/// Where data comes from, what the app looks like, and the slow settings nobody needs daily.
struct MinimalHealthSettingsSheet: View {
    @AppStorage(AppleHealthWriteback.enabledKey) var writesLocalRecords = false
    @Bindable var health: HealthStore
    let measurements: MeasurementCheckInStore
    @Binding var appearance: SpindleAppearance
    @Binding var sensorySafeMode: Bool
    let onOpenSetup: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State var calendarStatusText: String?
    @State private var showsSurvey = false

    var body: some View {
        NavigationStack {
            SpindleForm {
                Section("Look") {
                    Picker("Colours", selection: $appearance) {
                        ForEach(SpindleAppearance.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier(AccessibilityID.settingsAppearance)
                    Toggle("Calm mode: no motion or haptics", isOn: $sensorySafeMode)
                        .accessibilityIdentifier(AccessibilityID.settingsSensorySafeMode)
                }
                Section("You") {
                    NavigationLink("Nutrition goals") { NutritionGoalsView(health: health) }
                    Button("What Coach knows about you") { showsSurvey = true }
                    Button("Setup and reassessment", action: onOpenSetup)
                }
                Section("Where data comes from") {
                    appleHealthButton
                    Button(writesLocalRecords ? "Stop writing to Apple Health" :
                        "Write Spindle logs to Apple Health")
                    {
                        Task { await toggleWriteback() }
                    }
                    additionalHealthAccess
                    calendarButton
                    calendarStatus
                    fitatuLink
                }
                BackupSection()
            }
            .sheet(isPresented: $showsSurvey) {
                CoachIntakeView(store: .local) { showsSurvey = false }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.settingsDoneButton)
                }
            }
        }
    }

    private var appleHealthButton: some View {
        Button("Connect or sync Apple Health") {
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
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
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
