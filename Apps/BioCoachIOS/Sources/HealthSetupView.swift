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
                    HealthSourceConnectionsView(store: store)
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
