import SwiftUI

/// What the reader said, outlined in ink. Coach's own words sit on the ground without a bubble.
struct SpindleChatBubble<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .foregroundStyle(SpindlePalette.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .overlay {
                RoundedRectangle(cornerRadius: SpindleRadius.card, style: .continuous)
                    .strokeBorder(SpindlePalette.inkMuted, lineWidth: 1.5)
            }
    }
}
