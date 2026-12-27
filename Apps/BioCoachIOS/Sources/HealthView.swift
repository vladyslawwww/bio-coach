import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension AccessibilityID {
    static let fitatuImportLink = "biocoach.health.fitatuImportLink"
    static let dataDiagnosticsLink = "biocoach.health.dataDiagnosticsLink"
}

struct HealthView: View {
    let store: HealthStore
    let workouts: [WorkoutSession]
    @Binding var showsCheckIn: Bool
    @State private var showsFitatuImport = false
    @State private var showsSetup = false
    @State private var showsDiagnostics = false
    @State private var showsNutritionTargets = false
    @State private var showsMeasurements = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text("Health")
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier(AccessibilityID.healthTitle)

                    if store.authStatus == .sharingDenied || store.authStatus == .notAvailable {
                        deniedBanner
                    }

                    Button("Apple Health and Fitatu Setup") { showsSetup = true }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("biocoach.health.openSetup")
                    Button("View My Data Diagnostics") { showsDiagnostics = true }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(AccessibilityID.dataDiagnosticsLink)
                    NavigationLink("Portable Backup") {
                        PortableBackupView(healthSnapshots: store.repository) {
                            await store.reloadManualCheckInsAfterPortableImport()
                        }
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier(AccessibilityID.backupOpen)
                    Button("Measurements and progress photos") { showsMeasurements = true }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(AccessibilityID.measurementOpen)

                    if let banner = store.bannerMessage {
                        statusBannerView(banner: banner)
                    }

                    HealthMetricsView(
                        snapshot: store.todaySnapshot,
                        target: store.todayNutritionTarget,
                        explanation: store.todayNutritionExplanation,
                        isReviewed: store.reviewedNutritionDayIDs.contains(store.currentDayId),
                        onReview: { Task { await store.reviewTodayNutrition() } }
                    )
                    Button("Set weekly nutrition targets") { showsNutritionTargets = true }
                        .accessibilityIdentifier(AccessibilityID.healthNutritionTargets)
                    HealthCheckInView(store: store)
                    Button("Import Fitatu CSV") { showsFitatuImport = true }
                        .accessibilityIdentifier(AccessibilityID.fitatuImportLink)
                }
                .padding()
            }
            .refreshable { await store.reload() }
            .onChange(of: showsCheckIn) { _, isShowing in
                if isShowing, store.hasSavedManualCheckIn {
                    store.startEditing()
                }
            }
            .navigationDestination(isPresented: $showsCheckIn) {
                ScrollView {
                    if let banner = store.bannerMessage {
                        statusBannerView(banner: banner)
                    }
                    HealthCheckInView(store: store)
                        .padding()
                }
                .navigationTitle("Daily Check-In")
                .navigationBarTitleDisplayMode(.inline)
            }
            .sheet(isPresented: $showsFitatuImport) {
                NavigationStack {
                    #if DEBUG
                        FitatuImportView(
                            initialPreview: AppLaunchScenario.current() == .releaseProof
                                ? AppLaunchScenario.releaseProofFitatuPreview
                                : nil,
                            onImport: store.importFitatu,
                            onUndoLastImport: { _ in try await store.undoFitatuImport() }
                        )
                    #else
                        FitatuImportView(onImport: store.importFitatu, onUndoLastImport: { _ in
                            try await store.undoFitatuImport()
                        })
                    #endif
                }
            }
            .sheet(isPresented: $showsSetup) {
                HealthSetupView(store: store)
            }
            .sheet(isPresented: $showsDiagnostics) {
                DataDiagnosticsView(store: store, workouts: workouts)
            }
            .sheet(isPresented: $showsNutritionTargets) {
                NavigationStack { NutritionTargetAgreementView(store: store) }
            }
            .sheet(isPresented: $showsMeasurements) { MeasurementCheckInView(dataSource: store.dataSource) }
        }
    }

    private var deniedBanner: some View {
        Text("Health access is limited. You can record daily check-ins manually below.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityIdentifier(AccessibilityID.healthPermissionBanner)
    }

    private func statusBannerView(banner: String) -> some View {
        VStack(spacing: 8) {
            Text(banner)
                .font(.callout)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier(AccessibilityID.healthStatusBanner)
            if banner.contains("Retry") {
                Button("Retry Sync") {
                    Task { await store.retrySync() }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.healthRetryButton)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }
}
