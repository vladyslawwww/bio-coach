import SwiftUI

/// Voice input error with a way to fix or dismiss it.
struct CoachVoiceErrorBanner: View {
    let voice: VoiceInputStore
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let error = voice.errorMessage {
            VStack(alignment: .trailing, spacing: 0) {
                BioStatusBanner(message: error, systemImage: "mic.slash.fill", accent: BioColor.physique)
                HStack {
                    if
                        voice.needsMicrophoneAccess,
                        let settings = URL(string: UIApplication.openSettingsURLString)
                    {
                        Button("Open iOS Settings") { openURL(settings) }
                    }
                    Button("Dismiss") { voice.errorMessage = nil }
                }
                .font(.footnote)
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
            }
            .padding(.horizontal, BioSpacing.md)
            .padding(.top, BioSpacing.xs)
        }
    }
}
