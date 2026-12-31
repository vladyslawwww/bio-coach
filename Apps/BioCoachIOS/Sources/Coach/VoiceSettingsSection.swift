import BioCoachVoice
import SwiftUI

/// Voice input settings: recognizer choice plus the language controls that recognizer needs.
struct VoiceSettingsSection: View {
    @Bindable var voice: VoiceInputStore
    @State private var appleLanguages: [String] = []

    var body: some View {
        Section {
            Picker("Recognizer", selection: $voice.engine) {
                Text("Apple").tag(VoiceEngine.apple)
                Text("TinyASR").tag(VoiceEngine.tinyASR)
            }
            .accessibilityIdentifier(AccessibilityID.coachVoiceEnginePicker)
            switch voice.engine {
            case .apple: applePicker
            case .tinyASR: packsLink
            }
        } header: {
            Text("Voice Input")
        } footer: {
            Text(footer)
        }
        .task { appleLanguages = await AppleTranscriber.supportedLanguages() }
    }

    private var applePicker: some View {
        Picker("Language", selection: $voice.appleLanguage) {
            Text("Device language").tag("")
            ForEach(appleLanguages, id: \.self) { code in
                Text(VoiceLanguagePack.displayName(for: code)).tag(code)
            }
        }
        .pickerStyle(.navigationLink)
        .disabled(appleLanguages.isEmpty)
    }

    private var packsLink: some View {
        NavigationLink {
            VoicePacksView(voice: voice)
        } label: {
            LabeledContent("Languages") {
                Text(voice.spokenLanguages.isEmpty
                    ? "None"
                    : voice.spokenLanguages.map { VoiceLanguagePack.displayName(for: $0) }.formatted())
                    .lineLimit(1)
            }
        }
        .accessibilityIdentifier(AccessibilityID.coachVoicePacksLink)
    }

    private var footer: String {
        switch voice.engine {
        case .apple where !AppleTranscriber.isAvailable:
            "Apple voice input needs iOS 26. TinyASR works on this device."
        case .apple:
            "Recognizes one chosen language on this device."
        case .tinyASR:
            "Detects which of your languages you speak, on this device. One language per recording."
        }
    }
}
