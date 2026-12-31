import SwiftUI

/// What the reader said, outlined in ink. Coach's own words sit on the ground without a bubble.
struct BioChatBubble<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .foregroundStyle(BioColor.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .overlay {
                RoundedRectangle(cornerRadius: BioRadius.card, style: .continuous)
                    .strokeBorder(BioColor.inkMuted, lineWidth: 1.5)
            }
    }
}
