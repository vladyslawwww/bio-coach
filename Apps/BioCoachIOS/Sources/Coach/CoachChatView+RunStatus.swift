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
                        Text(store.reasoningSummary).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }
            thinkingIndicator.id("activity")
        } else if let thread = store.activeThread, let run = store.pendingRun(in: thread) {
            BioSurfaceCard {
                VStack(alignment: .leading, spacing: BioSpacing.sm) {
                    Label("Reply paused", systemImage: "pause.circle")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    if !run.draft.isEmpty {
                        CoachReplyContent(text: run.draft, isStreaming: true)
                    } else {
                        Text("Resume where Coach paused, or keep what was saved so far.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let summary = run.reasoningSummary {
                        DisclosureGroup("Reasoning summary") {
                            Text(summary).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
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
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier(AccessibilityID.coachResumeReply)
        Button("Keep partial reply", systemImage: "checkmark") {
            Task { await store.keepPartialRun(threadID: threadID) }
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier(AccessibilityID.coachKeepPartialReply)
    }
}
