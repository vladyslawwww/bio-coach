import SwiftUI

/// Continuous rounded chat bubble obeying Calm Kinetic Editorial tokens.
struct BioChatBubble<Content: View>: View {
    let isUser: Bool
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let userText: Color = colorScheme == .dark ? BioColor.canvasPrimary : .white
        content
            .foregroundStyle(isUser ? userText : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: BioRadius.card, style: .continuous)
                    .fill(isUser ? BioColor.strength : BioColor.surfaceCard)
                    .overlay {
                        if !isUser {
                            RoundedRectangle(cornerRadius: BioRadius.card, style: .continuous)
                                .strokeBorder(BioColor.strokeSubtle, lineWidth: 0.75)
                        }
                    }
            }
    }
}
