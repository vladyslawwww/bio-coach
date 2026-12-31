import SwiftUI

extension CoachChatView {
    @ViewBuilder
    var runStatus: some View {
        if isActiveTurnThread {
            if !store.draftResponse.isEmpty {
                SpindleSurfaceCard { CoachReplyContent(text: store.draftResponse, isStreaming: true) }
            }
            if !store.reasoningSummary.isEmpty {
                SpindleSurfaceCard {
                    DisclosureGroup("Reasoning summary") {
                        Text(store.reasoningSummary).foregroundStyle(SpindlePalette.inkMuted)
                            .textSelection(.enabled)
                    }
                }
            }
            thinkingIndicator.id("activity")
        } else if let thread = store.activeThread, let run = store.pendingRun(in: thread) {
            SpindleSurfaceCard {
                VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                    Label("Reply paused", systemImage: "pause.circle")
                        .font(.footnote.bold())
                        .foregroundStyle(SpindlePalette.inkMuted)
                    if !run.draft.isEmpty {
                        CoachReplyContent(text: run.draft, isPaused: true)
                    } else {
                        Text("Resume where Coach paused, or keep what was saved so far.")
                            .font(.subheadline)
                            .foregroundStyle(SpindlePalette.inkMuted)
                    }
                    if let summary = run.reasoningSummary {
                        DisclosureGroup("Reasoning summary") {
                            Text(summary).font(.callout).foregroundStyle(SpindlePalette.inkMuted)
                                .textSelection(.enabled)
                        }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: SpindleSpacing.sm) {
                            interruptedActions(threadID: thread.id)
                        }
                        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
                            interruptedActions(threadID: thread.id)
                        }
                    }
                    .disabled(store.isThinking)
                }
            }
        }
    }

    @ViewBuilder
    func interruptedActions(threadID: UUID) -> some View {
        Button("Resume reply", systemImage: "play.circle") {
            Task { await store.resumePendingRun(executor: executor) }
        }
        .buttonStyle(SpindlePrimaryButtonStyle())
        .accessibilityIdentifier(AccessibilityID.coachResumeReply)
        Button("Keep partial reply", systemImage: "checkmark") {
            Task { await store.keepPartialRun(threadID: threadID) }
        }
        .buttonStyle(SpindleSecondaryButtonStyle())
        .accessibilityIdentifier(AccessibilityID.coachKeepPartialReply)
    }
}
