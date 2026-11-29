import BioCoachSync
import SwiftUI

struct IntakeSourceSetupView: View {
    let healthStore: HealthStore
    let appleHealthMissing: Bool
    let fitatuMissing: Bool
    let onContinueManually: () -> Void

    @State private var isConnectingAppleHealth = false
    @State private var isConnectingFitatu = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Connect your health sources")
                        .font(.title2)
                        .accessibilityIdentifier(AccessibilityID.intakeSourcesTitle)
                    Text(
                        "Connect Apple Health and Fitatu before starting for a fuller picture. "
                            + "You can continue manually at any time."
                    )
                    .foregroundStyle(.secondary)
                }
                if appleHealthMissing {
                    appleHealthSection
                }
                if fitatuMissing {
                    fitatuSection
                }
                if healthStore.authStatus == .sharingDenied {
                    Section {
                        Text(
                            "Apple Health access was denied. You can change access and return here, "
                                + "or continue with manual answers now."
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier(AccessibilityID.intakeSourcesStatus)
                        if let settingsURL = URL(string: "app-settings:") {
                            Link("Review Apple Health access in Settings", destination: settingsURL)
                                .accessibilityIdentifier(AccessibilityID.intakeReviewSettings)
                        }
                    }
                }
                Section {
                    Button("Continue manually", action: onContinueManually)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier(AccessibilityID.intakeContinueManually)
                } footer: {
                    Text("Your answers stay editable. You can connect sources later in Health.")
                }
            }
            .navigationTitle("Source setup")
        }
    }

    private var appleHealthSection: some View {
        Section("Apple Health") {
            Text(
                "Steps, sleep, heart metrics, and activity insights will be unavailable "
                    + "until access is connected."
            )
            .font(.callout)
            Button(isConnectingAppleHealth ? "Requesting access…" : "Allow Apple Health access") {
                Task { await connectAppleHealth() }
            }
            .disabled(isConnectingAppleHealth)
            .accessibilityIdentifier(AccessibilityID.intakeAppleHealthConnect)
        }
    }

    private var fitatuSection: some View {
        Section("Fitatu") {
            Text(
                "In Fitatu, enable Apple Health in Settings → Linked apps. "
                    + "Nutrition insights will be unavailable until data is shared."
            )
            .font(.callout)
            Button(isConnectingFitatu ? "Checking Fitatu…" : "I connected Fitatu") {
                Task { await connectFitatu() }
            }
            .disabled(isConnectingFitatu)
            .accessibilityIdentifier(AccessibilityID.intakeFitatuConnect)
        }
    }

    private func connectAppleHealth() async {
        isConnectingAppleHealth = true
        defer { isConnectingAppleHealth = false }
        do {
            try await healthStore.reconnect(.appleHealth)
        } catch {
            healthStore.bannerMessage = "Couldn’t request Apple Health access. "
                + "You can retry or continue manually."
        }
    }

    private func connectFitatu() async {
        isConnectingFitatu = true
        defer { isConnectingFitatu = false }
        do {
            try await healthStore.reconnect(.fitatu)
        } catch {
            healthStore.bannerMessage = "Couldn’t refresh Fitatu data. "
                + "You can retry or continue manually."
        }
    }
}
