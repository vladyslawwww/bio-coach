import SwiftUI

/// Microphone: tap to record, tap again to turn speech into text.
struct VoiceButton: View {
    @Environment(\.spindleSensorySafe) private var sensorySafe
    let voice: VoiceInputStore
    /// What a tap starts, for VoiceOver.
    let purpose: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            label
                .frame(minWidth: 44, minHeight: 44)
        }
        .disabled(voice.phase == .transcribing)
        .accessibilityLabel(accessibilityLabel)
        .sensoryFeedback(.impact, trigger: isRecording) { _, _ in !sensorySafe }
    }

    @ViewBuilder
    private var label: some View {
        switch voice.phase {
        case .idle:
            Image(systemName: "mic").font(.title3)
        case .starting, .transcribing:
            ProgressView()
        case let .recording(since):
            HStack(spacing: 4) {
                Image(systemName: "stop.circle.fill").font(.title2)
                Text(since, style: .timer).monospacedDigit().fixedSize()
            }
            .foregroundStyle(.red)
        }
    }

    private var isRecording: Bool {
        if case .recording = voice.phase {
            true
        } else {
            false
        }
    }

    private var accessibilityLabel: String {
        switch voice.phase {
        case .idle: purpose
        case .starting: "Cancel dictation"
        case .recording: "Stop and transcribe"
        case .transcribing: "Transcribing"
        }
    }
}

/// What was understood so far, while speaking.
struct LiveVoiceText: View {
    let voice: VoiceInputStore

    var body: some View {
        if !voice.liveText.isEmpty {
            Text(voice.liveText)
                .foregroundStyle(SpindlePalette.inkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top], 8)
        }
    }
}

/// Ends a recording as soon as the screen it belongs to is out of sight.
struct VoiceLifecycle: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let voice: VoiceInputStore
    let isCovered: Bool
    var threadID: UUID?

    func body(content: Content) -> some View {
        content
            .onChange(of: isCovered || scenePhase == .background) { _, isHidden in
                if isHidden {
                    voice.finish()
                }
            }
            .onChange(of: threadID) { _, _ in voice.finish() }
            .onDisappear { voice.finish() }
    }
}
