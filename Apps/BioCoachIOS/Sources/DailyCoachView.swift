import BioCoachCoach
import SwiftUI

struct DailyCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store: DailyCoachStore

    init(brief: CoachingBriefResponse) {
        _store = State(initialValue: DailyCoachStore(brief: brief))
    }

    var body: some View {
        NavigationStack {
            List {
                Section("One next action") {
                    Text(store.brief.oneNextAction)
                        .font(.headline)
                        .accessibilityIdentifier(AccessibilityID.coachAction)
                    Text(store.brief.explanation)
                    if let generatedExplanation = store.generatedExplanation {
                        Text("On-device explanation")
                            .font(.subheadline.bold())
                        Text(generatedExplanation)
                    }
                    if let modelStatus = store.modelStatus {
                        Text(modelStatus)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier(AccessibilityID.coachModelStatus)
                    }
                }
                Button("Explain on Device") {
                    Task { await store.explainOnDevice() }
                }
                .accessibilityIdentifier(AccessibilityID.coachExplainButton)
                .disabled(store.isExplaining)
            }
            .navigationTitle(store.brief.headline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.closeCoachButton)
                }
            }
        }
    }
}
