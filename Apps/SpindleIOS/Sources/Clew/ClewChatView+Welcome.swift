import SpindleDomain
import SwiftUI

extension ClewChatView {
    var emptyClewBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.md) {
                SpindleMark.logo
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                Text("Ask or change anything")
                    .font(SpindleType.display(.largeTitle))
                    .accessibilityIdentifier(AccessibilityID.clewEmptyTitle)
                Text(
                    "Clew can read, explain and edit anything you logged. You can undo its changes."
                )
                .foregroundStyle(SpindlePalette.inkMuted)

                if let signal = store.proactiveSignals.first {
                    proactiveBanner(signal)
                    if let pattern = signal.patternID {
                        Button("Don’t show this again") { store.hidePattern(pattern) }
                            .buttonStyle(SpindleTextButtonStyle())
                            .accessibilityIdentifier(AccessibilityID.clewHidePattern)
                    }
                }

                if store.hasAPIKey {
                    starterPromptList
                } else {
                    Button("Add your API key") { showSettings = true }
                        .buttonStyle(SpindlePrimaryButtonStyle())
                        .accessibilityIdentifier(AccessibilityID.clewAddKeyButton)
                }
            }
            .foregroundStyle(SpindlePalette.ink)
            .padding(SpindleSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var starterPromptList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(starterPrompts, id: \.self) { prompt in
                Button { sendMessage(prompt) } label: {
                    Text(prompt)
                        .underline()
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
