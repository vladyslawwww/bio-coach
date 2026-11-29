import SwiftUI

struct DailyCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store: DailyCoachStore

    @State private var showsOpenAISettings = false
    @State private var showsMacBridgeSettings = false

    init(store: DailyCoachStore) {
        _store = State(initialValue: store)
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
                Button(showsOpenAISettings ? "Hide OpenAI Settings" : "OpenAI Settings") {
                    showsOpenAISettings.toggle()
                }
                .accessibilityIdentifier(AccessibilityID.openAISettings)
                if showsOpenAISettings {
                    OpenAISettingsView(store: store)
                }
                Button(showsMacBridgeSettings ? "Hide Mac Bridge Settings" : "Mac Bridge Settings") {
                    showsMacBridgeSettings.toggle()
                }
                .accessibilityIdentifier(AccessibilityID.macBridgeSettings)
                if showsMacBridgeSettings {
                    MacBridgeSettingsView(store: store)
                }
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
