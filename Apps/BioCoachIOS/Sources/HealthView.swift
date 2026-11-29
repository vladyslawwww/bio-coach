import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension AccessibilityID {
    static let fitatuImportLink = "biocoach.health.fitatuImportLink"
}

struct HealthView: View {
    let store: HealthStore
    @Binding var showsCheckIn: Bool
    @State private var showsFitatuImport = false
    @State private var showsSetup = false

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

                    if let banner = store.bannerMessage {
                        statusBannerView(banner: banner)
                    }

                    HealthMetricsView(snapshot: store.todaySnapshot)
                    HealthCheckInView(store: store)
                    Button("Import Fitatu CSV") { showsFitatuImport = true }
                        .accessibilityIdentifier(AccessibilityID.fitatuImportLink)
                }
                .padding()
            }
            .refreshable { await store.reload() }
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
                    FitatuImportView(onImport: store.importFitatu, onUndoLastImport: { _ in
                        try await store.undoFitatuImport()
                    })
                }
            }
            .sheet(isPresented: $showsSetup) {
                HealthSetupView(store: store)
            }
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
