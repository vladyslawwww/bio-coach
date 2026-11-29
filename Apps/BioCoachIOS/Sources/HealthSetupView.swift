import BioCoachSync
import SwiftUI

struct HealthSetupView: View {
    private enum Step: Int {
        case appleHealth = 1
        case fitatu
        case missingData

        var content: (title: String, instructions: String) {
            switch self {
            case .appleHealth:
                (
                    "Connect Apple Health",
                    "Choose which workouts, steps, sleep, heart metrics, and nutrition BioCoach can read."
                )
            case .fitatu:
                (
                    "Link Fitatu",
                    "In Fitatu, open Settings → Linked apps → Apple Health and allow nutrition writes. "
                        + "Pull to refresh in BioCoach after returning."
                )
            case .missingData:
                (
                    "When metrics are blank",
                    "A blank metric can mean Apple Health has no record yet or access is limited. "
                        + "Review BioCoach access in Apple Health. You can enter a check-in or "
                        + "import a Fitatu CSV anytime from the Health tab."
                )
            }
        }
    }

    let store: HealthStore
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.appleHealth
    @State private var requestingAccess = false
    @State private var authorizationFailed = false
    @State private var pendingRemoval: HealthSource?
    @State private var removalFailed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Step \(step.rawValue) of 3")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(step.content.title)
                        .font(.title.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(step.content.instructions)
                    stepActions
                    sourceConnectionsSection
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Health Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if step != .appleHealth {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back") {
                            step = step == .missingData ? .fitatu : .appleHealth
                        }
                        .accessibilityIdentifier("biocoach.health.setupBack")
                    }
                }
            }
        }
        .interactiveDismissDisabled(requestingAccess)
        .confirmationDialog(
            "Remove imported records?",
            isPresented: Binding(
                get: { pendingRemoval != nil },
                set: { isPresented in
                    if !isPresented {
                        pendingRemoval = nil
                    }
                }
            ),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { source in
            Button("Remove \(source.displayName) imported records", role: .destructive) {
                Task { await removeRetained(source) }
            }
            .accessibilityIdentifier("biocoach.health.confirmRemoveRetained")
            Button("Keep records", role: .cancel) {
                pendingRemoval = nil
            }
            .accessibilityIdentifier("biocoach.health.keepRetained")
        } message: { source in
            Text(
                "Disconnecting stops new sync and keeps past records. This removes retained "
                    + "\(source.displayName) imports only. Manual check-ins are not removed."
            )
        }
    }

    @ViewBuilder
    private var stepActions: some View {
        switch step {
        case .appleHealth:
            if store.authStatus == .notDetermined {
                Button("Choose Apple Health Access") {
                    requestingAccess = true
                    Task { await requestAccess() }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.healthRequestAuthButton)
                .disabled(requestingAccess)
            }
            if authorizationFailed {
                Text("Couldn’t ask for Apple Health access. Try again or continue setup.")
                    .foregroundStyle(.secondary)
            }
            Button(store.authStatus == .notDetermined ? "Skip for Now" : "Continue") {
                step = .fitatu
            }
            .accessibilityIdentifier("biocoach.health.setupSkip")
            .disabled(requestingAccess)
        case .fitatu:
            Button("Continue") { step = .missingData }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("biocoach.health.setupNext")
        case .missingData:
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("biocoach.health.setupDone")
        }
    }

    private var sourceConnectionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Health sources")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Disconnecting stops new sync. Past imported records with provenance are kept.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if removalFailed {
                Text("Couldn’t remove imported records. Nothing was changed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(HealthSource.allCases) { source in
                sourceRow(source)
            }
        }
        .padding(.top, 8)
    }

    private func sourceRow(_ source: HealthSource) -> some View {
        let connected = store.isConnected(source)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(source.displayName)
                    .font(.body.bold())
                Spacer()
                Text(connected ? "Connected" : "Disconnected")
                    .font(.callout)
                    .foregroundStyle(connected ? .primary : .secondary)
                sourceStatus(source)
            }
            Text("\(store.retainedCount(for: source)) retained imported records. Provenance is preserved.")
                .font(.caption)
                .foregroundStyle(.secondary)
            sourceControls(source, connected: connected)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func sourceControls(_ source: HealthSource, connected: Bool) -> some View {
        HStack(spacing: 8) {
            if connected {
                disconnectButton(source)
            } else {
                reconnectButton(source)
            }
            removeRetainedButton(source)
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder
    private func disconnectButton(_ source: HealthSource) -> some View {
        if source == .appleHealth {
            Button("Disconnect Apple Health") {
                Task { await store.disconnect(source) }
            }
            .accessibilityIdentifier("biocoach.health.disconnect.appleHealth")
        } else {
            Button("Disconnect Fitatu") {
                Task { await store.disconnect(source) }
            }
            .accessibilityIdentifier("biocoach.health.disconnect.fitatu")
        }
    }

    @ViewBuilder
    private func reconnectButton(_ source: HealthSource) -> some View {
        if source == .appleHealth {
            Button("Reconnect Apple Health") {
                Task { await reconnect(source) }
            }
            .accessibilityIdentifier("biocoach.health.reconnect.appleHealth")
        } else {
            Button("Reconnect Fitatu") {
                Task { await reconnect(source) }
            }
            .accessibilityIdentifier("biocoach.health.reconnect.fitatu")
        }
    }

    @ViewBuilder
    private func sourceStatus(_ source: HealthSource) -> some View {
        if source == .appleHealth {
            Text("")
                .accessibilityIdentifier("biocoach.health.sourceStatus.appleHealth")
        } else {
            Text("")
                .accessibilityIdentifier("biocoach.health.sourceStatus.fitatu")
        }
    }

    private func reconnect(_ source: HealthSource) async {
        removalFailed = false
        do {
            try await store.reconnect(source)
        } catch {
            authorizationFailed = true
        }
    }

    private func removeRetained(_ source: HealthSource) async {
        removalFailed = false
        do {
            try await store.removeRetainedRecords(for: source)
            pendingRemoval = nil
        } catch {
            removalFailed = true
        }
    }

    private func requestAccess() async {
        authorizationFailed = false
        defer { requestingAccess = false }
        do {
            try await store.requestAuthorization()
            step = .fitatu
        } catch {
            authorizationFailed = true
        }
    }
}

extension HealthSetupView {
    @ViewBuilder
    private func removeRetainedButton(_ source: HealthSource) -> some View {
        if source == .appleHealth {
            Button("Remove imported records") {
                pendingRemoval = source
                removalFailed = false
            }
            .accessibilityIdentifier("biocoach.health.removeRetained.appleHealth")
        } else {
            Button("Remove imported records") {
                pendingRemoval = source
                removalFailed = false
            }
            .accessibilityIdentifier("biocoach.health.removeRetained.fitatu")
        }
    }
}
