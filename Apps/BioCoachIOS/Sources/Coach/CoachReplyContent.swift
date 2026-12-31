import BioCoachCoach
import OpenUI
import SwiftUI

/// A Coach reply: formatted prose with any native components it includes.
struct CoachReplyContent: View {
    let text: String
    var isStreaming = false

    var body: some View {
        let segments = CoachReplySegment.split(text, isStreaming: isStreaming)
        ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
            switch segment {
            case let .prose(prose):
                Text(Self.formatted(prose)).lineSpacing(3).textSelection(.enabled)
            case let .component(source, isComplete):
                // Half a chart shows wrong numbers, so a block appears only once it is whole.
                if !isComplete, !isStreaming {
                    CoachComponentNotice()
                } else if !isComplete {
                    Label("Visual in progress", systemImage: "chart.xyaxis.line")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    CoachReplyComponent(source: source).padding(.vertical, BioSpacing.xs)
                }
            }
        }
    }

    private static func formatted(_ text: String) -> AttributedString {
        do {
            let options = AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
            let content = text.replacingOccurrences(
                of: #"(?m)^[-*] "#,
                with: "• ",
                options: .regularExpression
            )
            return try AttributedString(markdown: content, options: options)
        } catch {
            return AttributedString(text)
        }
    }
}

private struct CoachReplyComponent: View {
    let source: String
    @State private var hasErrors = false

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            OpenUIView(source, isStreaming: false)
                .openUILibrary(CoachComponents.library)
                .onOpenUIError { errors in
                    hasErrors = errors.contains { $0.severity != .warning }
                }
            if hasErrors {
                CoachComponentNotice()
            }
        }
    }
}
