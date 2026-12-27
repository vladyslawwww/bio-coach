import BioCoachPersistence
import SwiftUI

struct IntakeView: View {
    @State private var draft: IntakeDraft
    @State private var selectedQuestion: IntakeQuestion?
    @State private var answerText = ""
    @State private var saveFailed = false
    @Binding private var continuationFailed: Bool
    private let profileID: String
    private let store: IntakeDraftStore
    private let isOffline: Bool
    private let unavailableInsightsMessage: String?
    private let onContinue: (IntakeDraft) -> Void

    init(
        draft: IntakeDraft,
        profileID: String,
        store: IntakeDraftStore,
        isOffline: Bool,
        unavailableInsightsMessage: String? = nil,
        continuationFailed: Binding<Bool> = .constant(false),
        onContinue: @escaping (IntakeDraft) -> Void
    ) {
        _draft = State(initialValue: draft)
        self.profileID = profileID
        self.store = store
        self.isOffline = isOffline
        self.unavailableInsightsMessage = unavailableInsightsMessage
        _continuationFailed = continuationFailed
        self.onContinue = onContinue
    }

    private var activeQuestion: IntakeQuestion? {
        selectedQuestion ?? draft.nextUnansweredQuestion
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BioSpacing.lg) {
                    BioHeroActionCard(
                        eyebrow: "Starter week setup",
                        title: "Getting to know you",
                        subtitle: "A few choices help Bio-Coach build a realistic plan.",
                        artwork: .onboardingWelcome
                    ) {
                        EmptyView()
                    }
                    .accessibilityIdentifier(AccessibilityID.intakeTitle)
                    if isOffline {
                        BioStatusBanner(
                            message: "Saved locally while offline",
                            systemImage: "iphone.and.arrow.right.outward",
                            accent: BioColor.longevity
                        )
                        .accessibilityIdentifier(AccessibilityID.intakeOfflineStatus)
                    }
                    if let unavailableInsightsMessage {
                        BioStatusBanner(
                            message: "Some insights are unavailable: \(unavailableInsightsMessage)",
                            systemImage: "info.circle",
                            accent: BioColor.consistency
                        )
                        .accessibilityIdentifier(AccessibilityID.intakeUnavailableInsights)
                    }
                    currentStep
                    IntakeAnswersSection(draft: draft, onEdit: edit)
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Getting to know you")
            .onAppear(perform: prepareAnswer)
        }
    }

    @ViewBuilder
    private var currentStep: some View {
        if let question = activeQuestion {
            IntakeQuestionSection(
                question: question,
                isEditing: selectedQuestion != nil,
                saveFailed: saveFailed,
                answerText: $answerText
            ) {
                save(question)
            }
        } else {
            completionSection
        }
    }

    private var completionSection: some View {
        Section {
            Label("Your intake is saved", systemImage: "checkmark.circle")
                .font(.headline)
                .accessibilityIdentifier(AccessibilityID.intakeCompletedTitle)
            Text("You can review or change any answer before continuing.")
                .foregroundStyle(.secondary)
            Button("Continue to Today", action: complete)
                .accessibilityIdentifier(AccessibilityID.intakeContinueButton)
            Text(saveFailed || continuationFailed ? "Could not save your starter week. Please try again." :
                "")
        }
    }

    private func edit(_ question: IntakeQuestion) {
        selectedQuestion = question
        answerText = draft.answer(for: question) ?? ""
        saveFailed = false
    }

    private func complete() {
        onContinue(draft)
    }

    private func prepareAnswer() {
        guard let question = selectedQuestion ?? draft.nextUnansweredQuestion else {
            answerText = ""
            return
        }
        answerText = draft.answer(for: question) ?? ""
    }

    private func save(_ question: IntakeQuestion) {
        Task {
            do {
                try await store.save(answerText, for: question, profileID: profileID)
                draft = try await store.load(profileID: profileID)
                selectedQuestion = nil
                saveFailed = false
                prepareAnswer()
            } catch {
                saveFailed = true
            }
        }
    }
}
