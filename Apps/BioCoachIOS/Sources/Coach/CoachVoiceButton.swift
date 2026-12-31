import SwiftUI

/// Composer microphone: tap to record, tap again to turn speech into draft text.
struct CoachVoiceButton: View {
    let voice: VoiceInputStore
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            label
                .frame(minWidth: 44, minHeight: 44)
        }
        .disabled(voice.phase == .transcribing)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.coachVoiceButton)
        .sensoryFeedback(.impact, trigger: isRecording)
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
        case .idle: "Dictate message"
        case .starting: "Cancel dictation"
        case .recording: "Stop and transcribe"
        case .transcribing: "Transcribing"
        }
    }
}

/// Ends a recording as soon as the chat it belongs to is out of sight.
struct CoachVoiceLifecycle: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let voice: VoiceInputStore
    let isCovered: Bool
    let threadID: UUID?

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
