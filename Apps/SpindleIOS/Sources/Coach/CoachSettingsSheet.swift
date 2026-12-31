import SpindleCoach
import SpindleDomain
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

struct CoachSettingsSheet: View {
    @ObservedObject var store: CoachHarnessStore
    let voice: VoiceInputStore
    @Environment(\.dismiss) private var dismiss

    @FocusState private var focused: Bool
    @State private var apiKeyDraft = ""
    @State private var modelDraft = ""

    @AppStorage(CoachProactiveNotifications.enabledKey) var proactiveNotifications = false
    @AppStorage(CoachCalendarPreferences.titlesKey) var sharesCalendarTitles = false
    @AppStorage(CoachCalendarPreferences.rawHealthKey) var sharesRawHealth = false
    @AppStorage(CoachCalendarPreferences.photosKey) var sharesProgressPhotos = false
    @AppStorage("spindle.harness.publicResearch") var publicResearch = false

    var body: some View {
        NavigationStack {
            SpindleForm {
                Section("AI provider") {
                    Picker("Provider", selection: Binding(
                        get: { store.platform },
                        set: { next in
                            Task {
                                apiKeyDraft = ""
                                await store.selectPlatform(next)
                                modelDraft = store.model
                            }
                        }
                    )) {
                        ForEach(BYOKPlatform.allCases, id: \.self) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                }
                connection
                Section("Model") {
                    CoachModelPicker(store: store).pickerStyle(.navigationLink).labelsHidden()
                    TextField("Custom model ID", text: $modelDraft)
                        .focused($focused)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { store.saveModel(modelDraft) }
                    CoachEffortPicker(store: store)
                }

                Section("API key (keychain)") {
                    SecureField("Paste \(store.platform.displayName) API key", text: $apiKeyDraft)
                        .focused($focused)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier(AccessibilityID.coachAPIKeyField)
                    Button("Save key") {
                        Task {
                            store.saveModel(modelDraft)
                            await store.saveAPIKey(apiKeyDraft)
                            apiKeyDraft = ""
                        }
                    }
                    .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier(AccessibilityID.coachSaveKeyButton)
                    if store.hasAPIKey {
                        Button("Remove key", role: .destructive) {
                            Task { await store.removeAPIKey() }
                        }
                    }
                }

                VoiceSettingsSection(voice: voice)
                coachPrivacyAndNotifications
                CoachExaSettings(store: store)
                if store.hasLoadedTrainingStyle {
                    CoachTrainingDefaults(store: store, focus: $focused)
                } else {
                    Section("Training defaults") {
                        Text("Your saved defaults could not be read. Reopen Spindle to try again.")
                            .foregroundStyle(SpindlePalette.inkMuted)
                    }
                }
                CoachMemorySection(store: store)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("AI settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        store.saveModel(modelDraft)
                        dismiss()
                    }
                    .accessibilityIdentifier(AccessibilityID.coachSettingsDoneButton)
                }
            }
            .onChange(of: store.model, initial: true) { _, model in modelDraft = model }
        }
    }

    private var connection: some View {
        let state = store.connectionState
        return Section("Connection") {
            HStack {
                Circle().fill(state.tint).frame(width: 9, height: 9)
                Text(state.status)
                Spacer()
                if state.isConnected {
                    Text("\(store.discoveredModels.count) models").font(.footnote)
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
            }
            if case let .failed(reason) = state {
                Text(reason).font(.footnote).textSelection(.enabled)
            } else if
                case let .connected(_, _, detail?) = state,
                !store.discoveredModels.contains(where: { $0.id == store.model })
            {
                Text(detail).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
            }
            if store.platform == .gemini, let usage = store.lastGeminiCacheUsage {
                Text(usage).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
            }
            if let error = store.errorMessage {
                Text(error).font(.footnote).foregroundStyle(SpindlePalette.ink)
            }
            Button("Test and refresh models", systemImage: "arrow.clockwise") {
                store.saveModel(modelDraft)
                Task { await store.testConnection() }
            }
            .disabled(!store.hasAPIKey || state == .testing)
        }
    }
}
