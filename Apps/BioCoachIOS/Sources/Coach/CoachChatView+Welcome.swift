import BioCoachDomain
import SwiftUI

extension CoachChatView {
    var emptyCoachBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BioSpacing.md) {
                SpindleMark.logo
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                Text("Ask or change anything")
                    .font(SpindleType.display(.largeTitle))
                    .accessibilityIdentifier(AccessibilityID.coachEmptyTitle)
                Text(
                    "Coach can read, explain and edit anything you logged. You can undo its changes."
                )
                .foregroundStyle(BioColor.inkMuted)

                if let signal = store.proactiveSignals.first {
                    proactiveBanner(signal)
                }

                if store.hasAPIKey {
                    starterPromptList
                } else {
                    Button("Add your API key") { showSettings = true }
                        .buttonStyle(BioPrimaryButtonStyle())
                        .accessibilityIdentifier(AccessibilityID.coachAddKeyButton)
                }
            }
            .foregroundStyle(BioColor.ink)
            .padding(BioSpacing.lg)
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
