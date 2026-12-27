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
    var historySnapshots: [DailyHealthSnapshot] = []
    @Binding var showsCheckIn: Bool
    @State var showsFitatuImport = false
    @State var showsSetup = false
    @State var showsDiagnostics = false
    @State var showsNutritionTargets = false
    @State var showsMeasurements = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BioSpacing.lg) {
                    Text("Health")
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier(AccessibilityID.healthTitle)

                    if store.authStatus == .sharingDenied || store.authStatus == .notAvailable {
                        deniedBanner
                    }

                    if let banner = store.bannerMessage {
                        statusBannerView(banner: banner)
                    }

                    HealthMetricsView(
                        snapshot: store.todaySnapshot,
                        history: historySnapshots.count >= store.snapshots.count
                            ? historySnapshots
                            : store.snapshots,
                        target: store.todayNutritionTarget,
                        explanation: store.todayNutritionExplanation,
                        isReviewed: store.reviewedNutritionDayIDs.contains(store.currentDayId),
                        onReview: { Task { await store.reviewTodayNutrition() } }
                    )

                    HealthCheckInView(store: store)

                    toolsAndRecordsCard
                }
                .padding(.horizontal)
                .padding(.top, BioSpacing.sm)
                .padding(.bottom, 36)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .bioCanvasBackground()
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
                .bioCanvasBackground()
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
        BioStatusBanner(
            message: "Health access is limited. You can record daily check-ins manually below.",
            systemImage: "hand.raised.fill",
            accent: BioColor.consistency
        )
        .accessibilityIdentifier(AccessibilityID.healthPermissionBanner)
    }

    private func statusBannerView(banner: String) -> some View {
        BioSurfaceCard(tint: BioColor.strength) {
            Text(banner)
                .font(.callout)
                .accessibilityIdentifier(AccessibilityID.healthStatusBanner)
            if banner.contains("Retry") {
                Button("Retry Sync") {
                    Task { await store.retrySync() }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.healthRetryButton)
            }
        }
    }
}
