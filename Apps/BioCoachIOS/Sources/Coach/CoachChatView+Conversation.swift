import SwiftUI

extension CoachChatView {
    @ViewBuilder
    private var runStatus: some View {
        if isActiveTurnThread {
            if !store.draftResponse.isEmpty {
                BioSurfaceCard { CoachReplyContent(text: store.draftResponse, isStreaming: true) }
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
    private func interruptedActions(threadID: UUID) -> some View {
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

    @ViewBuilder
    var conversationBody: some View {
        let messages = store.activeThread?.messages ?? []
        if messages.isEmpty {
            emptyCoachBody
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: BioSpacing.sm) {
                        ForEach(messages) { message in
                            messageRow(message).id(message.id)
                        }
                        runStatus
                    }
                    .padding(BioSpacing.md)
                }
                .onChange(of: store.liveActivitySteps) { _, _ in
                    if store.isThinking {
                        proxy.scrollTo("activity", anchor: .bottom)
                    }
                }
                .onChange(of: messages.last?.id, initial: true) { _, _ in
                    scrollToLatest(proxy, lastID: messages.last?.id)
                }
            }
        }
    }

    private func scrollToLatest(_ proxy: ScrollViewProxy, lastID: UUID?) {
        if isActiveTurnThread {
            proxy.scrollTo("activity", anchor: .bottom)
        } else if let lastID {
            proxy.scrollTo(lastID, anchor: .bottom)
        }
    }
}
