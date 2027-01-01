import SwiftUI

extension CoachChatView {
    @ViewBuilder
    var conversationBody: some View {
        let messages = store.activeThread?.messages ?? []
        if messages.isEmpty {
            emptyCoachBody
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: SpindleSpacing.sm) {
                        ForEach(messages) { message in
                            messageRow(message).id(message.id)
                        }
                        runStatus
                    }
                    .padding(SpindleSpacing.md)
                }
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentSize.height - geometry.visibleRect.maxY < 120
                } action: { _, nearBottom in
                    followsLiveReply = nearBottom
                }
                .onChange(of: store.liveActivitySteps) { _, _ in
                    if isActiveTurnThread, followsLiveReply {
                        proxy.scrollTo("activity", anchor: .bottom)
                    }
                }
                .onChange(of: store.draftResponse) { _, _ in
                    if followsLiveReply {
                        proxy.scrollTo("activity", anchor: .bottom)
                    }
                }
                .onChange(of: messages.last?.id, initial: true) { _, _ in
                    if isActiveTurnThread {
                        proxy.scrollTo("activity", anchor: .bottom)
                    } else if let lastID = messages.last?.id {
                        proxy.scrollTo(lastID, anchor: .bottom)
                    }
                }
            }
        }
    }
}
