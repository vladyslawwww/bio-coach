import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

struct HealthView: View {
    let store: HealthStore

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
                        limitedAccessBanner
                    }

                    if let banner = store.bannerMessage {
                        statusBannerView(banner: banner)
                    }

                    HealthMetricsView(snapshot: store.todaySnapshot)
                    HealthCheckInView(store: store)
                }
                .padding()
            }
            .task {
                await store.loadOnAppear()
            }
        }
    }

    private var limitedAccessBanner: some View {
        let message = store.authStatus == .notAvailable
            ? "Apple Health is unavailable on this device. You can record daily check-ins manually below."
            : "Health access is limited. You can record daily check-ins manually below."
        return Text(message)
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
            Text("Read steps, energy, sleep, heart metrics, and Fitatu nutrition.")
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
