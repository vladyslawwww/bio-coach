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
        .disabled(isBusy)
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

    private var isBusy: Bool {
        voice.phase == .starting || voice.phase == .transcribing
    }

    private var accessibilityLabel: String {
        switch voice.phase {
        case .idle: "Dictate message"
        case .starting: "Starting microphone"
        case .recording: "Stop and transcribe"
        case .transcribing: "Transcribing"
        }
    }
}
