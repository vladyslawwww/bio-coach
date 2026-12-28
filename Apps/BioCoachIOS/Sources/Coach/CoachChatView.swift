import BioCoachDomain
import SwiftUI

/// Clean BYOK-only AI chat harness screen: conversation stream, tool action pills with Undo, and composer.
struct CoachChatView: View {
    @ObservedObject var store: CoachHarnessStore
    let executor: BioCoachAppToolExecutor

    @State var draft = ""
    @State var showSettings = false
    @State var showThreads = false

    let starterPrompts = [
        "Build a 4-day Upper/Lower routine",
        "Analyze my recent workouts & PRs",
        "Plan my gym sessions this week",
        "Review my sleep, steps & recovery",
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let error = store.errorMessage {
                    BioStatusBanner(
                        message: error,
                        systemImage: "exclamationmark.triangle.fill",
                        accent: BioColor.physique
                    )
                    .padding(.horizontal, BioSpacing.md)
                    .padding(.top, BioSpacing.xs)
                }
                conversationBody
                composerBar
            }
            .bioCanvasBackground()
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showThreads = true } label: {
                        Image(systemName: "sidebar.left")
                    }
                    .accessibilityIdentifier(AccessibilityID.coachThreadsButton)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { store.startNewThread() } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityIdentifier(AccessibilityID.coachNewChatButton)
                    Button { showSettings = true } label: {
                        Image(systemName: store.hasAPIKey ? "key.fill" : "key")
                            .foregroundStyle(store.hasAPIKey ? BioColor.longevity : BioColor.consistency)
                    }
                    .accessibilityIdentifier(AccessibilityID.coachSettingsButton)
                }
            }
            .sheet(isPresented: $showSettings) { CoachSettingsSheet(store: store) }
            .sheet(isPresented: $showThreads) { CoachThreadsSheet(store: store) }
            .task { await store.load() }
        }
    }

    @ViewBuilder
    private var conversationBody: some View {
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
                        if store.isThinking {
                            thinkingIndicator
                        }
                    }
                    .padding(BioSpacing.md)
                }
                .onChange(of: messages.count) { _, _ in
                    if let lastID = messages.last?.id {
                        proxy.scrollTo(lastID, anchor: .bottom)
                    }
                }
            }
        }
    }

    private var composerBar: some View {
        HStack(spacing: BioSpacing.xs) {
            TextField("Message Coach...", text: $draft, axis: .vertical)
                .lineLimit(1 ... 4)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(BioColor.surfaceCard, in: Capsule())
                .accessibilityIdentifier(AccessibilityID.coachInputField)
            Button {
                sendMessage(draft)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title)
                    .foregroundStyle(canSend ? BioColor.strength : BioColor.slateMist)
            }
            .disabled(!canSend)
            .accessibilityIdentifier(AccessibilityID.coachSendButton)
        }
        .padding(.horizontal, BioSpacing.md)
        .padding(.vertical, BioSpacing.sm)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.isThinking
    }

    func sendMessage(_ text: String) {
        let payload = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else { return }
        draft = ""
        Task { await store.send(payload, executor: executor) }
    }
}
