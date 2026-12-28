import BioCoachCoach
import BioCoachDomain
import SwiftUI

extension BYOKPlatform {
    var displayName: String {
        switch self {
        case .openAI: "OpenAI"
        case .anthropic: "Anthropic"
        case .gemini: "Gemini"
        }
    }
}

/// Simple 3-field BYOK API Key + Model + Memory settings sheet (zero MacBridge / Apple Intelligence).
struct CoachSettingsSheet: View {
    @ObservedObject var store: CoachHarnessStore
    @Environment(\.dismiss) private var dismiss

    @State private var apiKeyDraft = ""
    @State private var modelDraft = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("BYOK Provider") {
                    Picker("Provider", selection: Binding(
                        get: { store.platform },
                        set: { next in
                            Task {
                                await store.selectPlatform(next)
                                modelDraft = store.model
                            }
                        }
                    )) {
                        ForEach(BYOKPlatform.allCases, id: \.self) { item in
                            Text(item.displayName).tag(item)
                        }
                    }

                    Picker("Model preset", selection: $modelDraft) {
                        ForEach(
                            BYOKHarnessConfig.suggestedModels(for: store.platform),
                            id: \.self
                        ) { preset in
                            Text(preset).tag(preset)
                        }
                    }
                    .onChange(of: modelDraft) { _, newValue in
                        store.saveModel(newValue)
                    }

                    TextField("Custom model ID", text: $modelDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { store.saveModel(modelDraft) }
                }

                Section("API Key (Keychain)") {
                    SecureField("Paste \(store.platform.displayName) API key", text: $apiKeyDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier(AccessibilityID.coachAPIKeyField)
                    Button("Save Key") {
                        Task {
                            store.saveModel(modelDraft)
                            await store.saveAPIKey(apiKeyDraft)
                            apiKeyDraft = ""
                        }
                    }
                    .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier(AccessibilityID.coachSaveKeyButton)
                    if store.hasAPIKey {
                        Button("Remove Key", role: .destructive) {
                            Task { await store.removeAPIKey() }
                        }
                    }
                }

                Section("Remembered Context (\(store.memories.count))") {
                    if store.memories.isEmpty {
                        Text("Coach remembers goals, injuries, and preferences as you chat.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.memories) { note in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(note.category.uppercased())
                                    .font(.caption2.bold())
                                    .foregroundStyle(.secondary)
                                Text(note.content).font(.subheadline)
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                let id = store.memories[idx].id
                                Task { await store.deleteMemory(id: id) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("AI Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        store.saveModel(modelDraft)
                        dismiss()
                    }
                    .accessibilityIdentifier(AccessibilityID.coachSettingsDoneButton)
                }
            }
            .onAppear { modelDraft = store.model }
        }
    }
}
