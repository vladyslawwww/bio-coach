import BioCoachPersistence
import SwiftUI

struct IntakeGateView<Content: View>: View {
    private let profileID: String
    private let store: IntakeDraftStore
    private let content: Content
    private let initialAnswers: [IntakeQuestion: String]
    private let isOffline: Bool
    private let startsWithLoadError: Bool
    @State private var draft: IntakeDraft?
    @State private var didContinue = false
    @State private var loadFailed = false

    init(
        profileID: String,
        store: IntakeDraftStore,
        initialAnswers: [IntakeQuestion: String] = [:],
        isOffline: Bool = false,
        startsWithLoadError: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.profileID = profileID
        self.store = store
        self.initialAnswers = initialAnswers
        self.isOffline = isOffline
        self.startsWithLoadError = startsWithLoadError
        self.content = content()
    }

    var body: some View {
        Group {
            if didContinue || draft?.hasContinued == true {
                content
            } else if let draft {
                IntakeView(draft: draft, profileID: profileID, store: store, isOffline: isOffline) {
                    didContinue = true
                }
            } else if loadFailed {
                ContentUnavailableView {
                    Label("Intake is unavailable", systemImage: "arrow.clockwise")
                        .accessibilityIdentifier(AccessibilityID.intakeTitle)
                } description: {
                    Text("Your saved answers are still on this device. Try loading them again.")
                } actions: {
                    Button("Try Again") { loadDraft(isRetry: true) }
                        .accessibilityIdentifier(AccessibilityID.intakeRetryButton)
                }
            } else {
                ProgressView("Loading your saved answers")
            }
        }
        .task { loadDraft() }
    }

    private func loadDraft(isRetry: Bool = false) {
        Task {
            do {
                if startsWithLoadError, !isRetry {
                    loadFailed = true
                    return
                }
                for (question, answer) in initialAnswers {
                    try await store.save(answer, for: question, profileID: profileID)
                }
                draft = try await store.load(profileID: profileID)
                loadFailed = false
            } catch {
                loadFailed = true
            }
        }
    }
}
