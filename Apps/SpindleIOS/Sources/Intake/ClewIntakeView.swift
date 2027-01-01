import SpindlePersistence
import SwiftUI

struct ClewIntakeView: View {
    private static let profileID = "primary"
    let store: IntakeDraftStore
    let onClose: () -> Void
    @State var draft: IntakeDraft?
    @State var question: IntakeQuestion?
    @State var answer = ""
    @State var isSaving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            SpindleForm {
                Section {
                    Text(
                        "Clew is the AI assistant in Spindle. Say what you want to work on, "
                            + "and it uses your answers in chat."
                    )
                }
                surveyQuestions
                if let error {
                    Section {
                        Text(error).foregroundStyle(SpindlePalette.inkMuted)
                        Button("Reload saved answers") { Task { await load() } }
                    }
                }
            }
            .navigationTitle("Clew survey")
            .spindleKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(draft?.isComplete == true ? "Done" : "Finish later", action: onClose)
                        .accessibilityIdentifier("intake.close")
                }
            }
            .task { await load() }
        }
    }

    func select(_ item: IntakeQuestion?, in draft: IntakeDraft) {
        question = item
        answer = item.flatMap { draft.answer(for: $0) } ?? ""
    }

    private func load() async {
        do {
            let loaded = try await store.load(profileID: Self.profileID)
            draft = loaded
            select(loaded.nextUnansweredQuestion, in: loaded)
            error = nil
        } catch {
            self.error = "Could not load your saved survey."
        }
    }

    func clear(_ item: IntakeQuestion) async {
        answer = ""
        await save(item)
    }

    func save(_ item: IntakeQuestion) async {
        let cleanedAnswer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if
            item == .age, !cleanedAnswer.isEmpty,
            Int(cleanedAnswer).map({ (1 ... 125).contains($0) }) != true
        {
            error = "Enter age as a whole number from 1 to 125."
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await store.save(cleanedAnswer, for: item, profileID: Self.profileID)
            let saved = try await store.load(profileID: Self.profileID)
            draft = saved
            select(saved.nextUnansweredQuestion, in: saved)
            if saved.isComplete {
                try await store.complete(profileID: Self.profileID)
            }
            error = nil
        } catch {
            self.error = "Could not save your answer. Your current answer is still in the form."
        }
    }
}
