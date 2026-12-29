import BioCoachDomain
import SwiftUI

extension CoachChatView {
    @ViewBuilder
    func messageRow(_ message: CoachChatMessage) -> some View {
        if message.role == .user {
            BioChatBubble(isUser: true) {
                VStack(alignment: .leading) {
                    messageAttachmentStrip(message.attachments)
                    if !message.text.isEmpty {
                        Text(message.text)
                    }
                }
            }
            .padding(.leading, 32)
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            BioSurfaceCard {
                Label("Coach", systemImage: "sparkles").font(.caption.bold()).foregroundStyle(.secondary)
                if !message.attachments.isEmpty {
                    messageAttachmentStrip(message.attachments)
                }
                markdown(message.text).lineSpacing(3).textSelection(.enabled)
                if !message.toolActions.isEmpty {
                    Divider()
                    DisclosureGroup {
                        ForEach(message.toolActions) { action in
                            toolActionChip(action, in: message)
                        }
                    } label: {
                        HStack {
                            Text("Agent actions")
                            Text(message.toolActions.count.formatted())
                                .padding(.horizontal, 7).background(BioColor.surfaceSunken, in: Capsule())
                        }.font(.subheadline.weight(.medium))
                    }
                }
            }
        }
    }

    private func markdown(_ text: String) -> Text {
        do {
            let options = AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
            let content = text.replacingOccurrences(
                of: #"(?m)^[-*] "#,
                with: "• ",
                options: .regularExpression
            )
            return try Text(AttributedString(markdown: content, options: options))
        } catch {
            return Text(text)
        }
    }
}
