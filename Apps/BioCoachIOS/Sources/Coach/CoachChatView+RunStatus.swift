import SwiftUI

extension CoachChatView {
    @ViewBuilder
    var runStatus: some View {
        if isActiveTurnThread {
            if !store.draftResponse.isEmpty {
                BioSurfaceCard { CoachReplyContent(text: store.draftResponse, isStreaming: true) }
            }
            if !store.reasoningSummary.isEmpty {
                BioSurfaceCard {
                    DisclosureGroup("Reasoning summary") {
                        Text(store.reasoningSummary).foregroundStyle(BioColor.inkMuted)
                            .textSelection(.enabled)
                    }
                }
            }
            thinkingIndicator.id("activity")
        } else if let thread = store.activeThread, let run = store.pendingRun(in: thread) {
            BioSurfaceCard {
                VStack(alignment: .leading, spacing: BioSpacing.sm) {
                    Label("Reply paused", systemImage: "pause.circle")
                        .font(.footnote.bold())
                        .foregroundStyle(BioColor.inkMuted)
                    if !run.draft.isEmpty {
                        CoachReplyContent(text: run.draft, isPaused: true)
                    } else {
                        Text("Resume where Coach paused, or keep what was saved so far.")
                            .font(.subheadline)
                            .foregroundStyle(BioColor.inkMuted)
                    }
                    if let summary = run.reasoningSummary {
                        DisclosureGroup("Reasoning summary") {
                            Text(summary).font(.callout).foregroundStyle(BioColor.inkMuted)
                                .textSelection(.enabled)
                        }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: BioSpacing.sm) {
                            interruptedActions(threadID: thread.id)
                        }
                        VStack(alignment: .leading, spacing: BioSpacing.xs) {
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
        .buttonStyle(BioPrimaryButtonStyle())
        .accessibilityIdentifier(AccessibilityID.coachResumeReply)
        Button("Keep partial reply", systemImage: "checkmark") {
            Task { await store.keepPartialRun(threadID: threadID) }
        }
        .buttonStyle(BioSecondaryButtonStyle())
        .accessibilityIdentifier(AccessibilityID.coachKeepPartialReply)
    }
}
