import SwiftUI

/// Voice input error with a way to fix or dismiss it.
struct CoachVoiceErrorBanner: View {
    let voice: VoiceInputStore
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let error = voice.errorMessage {
            VStack(alignment: .trailing, spacing: 0) {
                SpindleStatusBanner(message: error, systemImage: "mic.slash.fill")
                HStack {
                    if
                        voice.needsMicrophoneAccess,
                        let settings = URL(string: UIApplication.openSettingsURLString)
                    {
                        Button("Open iOS settings") { openURL(settings) }
                    }
                    Button("Dismiss") { voice.errorMessage = nil }
                }
                .font(.footnote)
                .foregroundStyle(SpindlePalette.ink)
                .buttonStyle(SpindleTextButtonStyle())
            }
            .padding(.horizontal, SpindleSpacing.md)
            .padding(.top, SpindleSpacing.xs)
        }
    }
}
