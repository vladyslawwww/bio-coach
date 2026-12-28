import BioCoachPersistence
import SwiftUI

struct IntakeView: View {
    @State private var draft: IntakeDraft
    @State var selectedQuestion: IntakeQuestion?
    @State var answerText = ""
    @State var saveFailed = false
    @Binding var continuationFailed: Bool
    private let profileID: String
    private let store: IntakeDraftStore
    let isOffline: Bool
    let unavailableInsightsMessage: String?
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

    var activeQuestion: IntakeQuestion? {
        selectedQuestion ?? draft.nextUnansweredQuestion
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BioSpacing.lg) {
                    intakeHeaderAndBanners
                    currentStep
                    IntakeAnswersSection(draft: draft, onEdit: edit)
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .bioCanvasBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear(perform: prepareAnswer)
        }
    }

    private func edit(_ question: IntakeQuestion) {
        selectedQuestion = question
        answerText = draft.answer(for: question) ?? ""
        saveFailed = false
    }

    func complete() {
        onContinue(draft)
    }

    private func prepareAnswer() {
        guard let question = selectedQuestion ?? draft.nextUnansweredQuestion else {
            answerText = ""
            return
        }
        answerText = draft.answer(for: question) ?? ""
    }

    func save(_ question: IntakeQuestion) {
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
