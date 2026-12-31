import OpenUI
import SpindleCoach
import SwiftUI

/// A Coach reply: formatted prose with any native components it includes.
struct CoachReplyContent: View {
    let text: String
    var isStreaming = false
    /// Cut off for now. The rest may still come, but nothing changes until the reply resumes.
    var isPaused = false

    var body: some View {
        let mayContinue = isStreaming || isPaused
        let segments = CoachReplySegment.split(text, isStreaming: mayContinue)
        ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
            switch segment {
            case let .prose(prose):
                CoachRichText(source: prose, isStreaming: isStreaming)
            case let .component(source, isComplete):
                // Half a chart shows wrong numbers, so a block appears only once it is whole.
                if !isComplete, !mayContinue {
                    CoachComponentNotice()
                } else if !isComplete {
                    Label("Visual in progress", systemImage: "chart.xyaxis.line")
                        .font(.footnote)
                        .foregroundStyle(SpindlePalette.inkMuted)
                } else {
                    CoachReplyComponent(source: source).padding(.vertical, SpindleSpacing.xs)
                }
            }
        }
    }
}

private struct CoachReplyComponent: View {
    let source: String
    @State private var hasErrors = false

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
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
