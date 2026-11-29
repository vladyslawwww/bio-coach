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
            if didContinue {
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

private struct IntakeView: View {
    @State private var draft: IntakeDraft
    @State private var selectedQuestion: IntakeQuestion?
    @State private var answerText = ""
    @State private var saveFailed = false
    private let profileID: String
    private let store: IntakeDraftStore
    private let isOffline: Bool
    private let onContinue: () -> Void

    init(
        draft: IntakeDraft,
        profileID: String,
        store: IntakeDraftStore,
        isOffline: Bool,
        onContinue: @escaping () -> Void
    ) {
        _draft = State(initialValue: draft)
        self.profileID = profileID
        self.store = store
        self.isOffline = isOffline
        self.onContinue = onContinue
    }

    private var activeQuestion: IntakeQuestion? {
        selectedQuestion ?? draft.nextUnansweredQuestion
    }

    private var answeredQuestions: [IntakeQuestion] {
        IntakeQuestion.allCases.filter { question in
            guard let answer = draft.answer(for: question) else { return false }
            return !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Getting to know you")
                        .font(.title2)
                        .accessibilityIdentifier(AccessibilityID.intakeTitle)
                }
                if isOffline {
                    Section {
                        Label("Saved locally while offline", systemImage: "iphone.and.arrow.right.outward")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier(AccessibilityID.intakeOfflineStatus)
                    }
                }
                if draft.isComplete, selectedQuestion == nil {
                    Section {
                        Label("Your intake is saved", systemImage: "checkmark.circle")
                            .font(.headline)
                            .accessibilityIdentifier(AccessibilityID.intakeCompletedTitle)
                        Text("You can review or change any answer before continuing.")
                            .foregroundStyle(.secondary)
                        Button("Continue to Today", action: onContinue)
                            .accessibilityIdentifier(AccessibilityID.intakeContinueButton)
                    }
                } else if let question = activeQuestion {
                    Section {
                        Text(question.prompt)
                            .font(.headline)
                            .accessibilityIdentifier(AccessibilityID.intakeQuestion)
                        if selectedQuestion == nil {
                            TextField("Your answer", text: $answerText, axis: .vertical)
                                .lineLimit(3 ... 6)
                                .accessibilityIdentifier(AccessibilityID.intakeAnswerField)
                        } else {
                            TextField("Your answer", text: $answerText, axis: .vertical)
                                .lineLimit(3 ... 6)
                                .accessibilityIdentifier(AccessibilityID.intakeEditAnswerField)
                        }
                        Button(selectedQuestion == nil ? "Save and continue" : "Save answer") {
                            save(question)
                        }
                        .disabled(answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier(AccessibilityID.intakeSaveAnswer)
                        if saveFailed {
                            Text("Your answer could not be saved. Please try again.")
                                .foregroundStyle(.secondary)
                        }
                    } header: {
                        Text(progressText(for: question))
                            .accessibilityIdentifier(AccessibilityID.intakeProgress)
                    } footer: {
                        Text("Saved on this device. You can pause and return whenever you want.")
                    }
                }

                if !answeredQuestions.isEmpty {
                    Section("Your answers") {
                        ForEach(answeredQuestions) { question in
                            Button {
                                selectedQuestion = question
                                answerText = draft.answer(for: question) ?? ""
                                saveFailed = false
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(question.title)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text(draft.answer(for: question) ?? "")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .accessibilityIdentifier(AccessibilityID.intakeEditAnswer)
                        }
                    }
                }
            }
            .navigationTitle("Getting to know you")
            .onAppear(perform: prepareAnswer)
            .onChange(of: selectedQuestion) { _, _ in prepareAnswer() }
        }
    }

    private func progressText(for question: IntakeQuestion) -> String {
        let index = IntakeQuestion.allCases.firstIndex(of: question) ?? 0
        return "Question \(index + 1) of \(IntakeQuestion.allCases.count)"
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
