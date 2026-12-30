import SwiftUI

extension CoachChatView {
    @ViewBuilder
    private var runStatus: some View {
        if store.activeTurnThreadID == store.activeThreadID, store.isThinking {
            if !store.draftResponse.isEmpty {
                BioSurfaceCard { Text(store.draftResponse).textSelection(.enabled) }
            }
            thinkingIndicator.id("activity")
        } else if let thread = store.activeThread, let run = store.pendingRun(in: thread) {
            if !run.draft.isEmpty {
                BioSurfaceCard { Text(run.draft).textSelection(.enabled) }
            }
            HStack {
                Button("Resume reply", systemImage: "play.circle") {
                    Task { await store.resumePendingRun(executor: executor) }
                }
                .accessibilityIdentifier(AccessibilityID.coachResumeReply)
                Button("Keep partial reply", systemImage: "checkmark") {
                    Task { await store.keepPartialRun(threadID: thread.id) }
                }
                .accessibilityIdentifier(AccessibilityID.coachKeepPartialReply)
            }
            .disabled(store.isThinking)
        }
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
                    if let lastID = messages.last?.id {
                        proxy.scrollTo(lastID, anchor: .bottom)
                    }
                }
            }
        }
    }
}
