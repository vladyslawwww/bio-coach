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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text("Health")
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier(AccessibilityID.healthTitle)

                    if store.authStatus == .notDetermined {
                        permissionAskCard
                    } else if store.authStatus == .sharingDenied || store.authStatus == .notAvailable {
                        deniedBanner
                    }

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

    private var permissionAskCard: some View {
        VStack(spacing: 8) {
            Text("Connect Apple Health")
                .font(.headline)
            Text("Read workouts, steps, sleep, heart metrics, and Fitatu nutrition.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Connect Apple Health") {
                Task { await store.requestAuthorization() }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.healthRequestAuthButton)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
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
