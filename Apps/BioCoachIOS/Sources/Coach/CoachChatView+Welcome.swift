import BioCoachDomain
import SwiftUI

extension CoachChatView {
    var emptyCoachBody: some View {
        ScrollView {
            VStack(spacing: BioSpacing.md) {
                Spacer(minLength: 28)
                Image(systemName: "sparkles")
                    .font(.title2.weight(.semibold))
                    .bioIconBadge(color: BioColor.readiness, size: 56)
                Text("Ask Coach anything")
                    .font(.title3.weight(.semibold))
                    .accessibilityIdentifier(AccessibilityID.coachEmptyTitle)
                Text(
                    "Ask about a workout, share a photo, or plan your week."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, BioSpacing.lg)

                if let signal = store.proactiveSignals.first {
                    proactiveBanner(signal)
                }

                if !store.hasAPIKey {
                    Button { showSettings = true } label: {
                        Label("Add API Key", systemImage: "key.fill")
                    }
                    .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.strength))
                    .frame(maxWidth: 210)
                    .accessibilityIdentifier(AccessibilityID.coachAddKeyButton)
                }

                if store.hasAPIKey {
                    starterPromptList
                }
            }
            .padding(BioSpacing.md)
        }
    }

    private var starterPromptList: some View {
        VStack(spacing: BioSpacing.xs) {
            ForEach(starterPrompts, id: \.self) { prompt in
                Button { sendMessage(prompt) } label: {
                    HStack {
                        Text(prompt).font(.subheadline).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(BioColor.surfaceCard, in: .rect(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, BioSpacing.xs)
    }
}
