import BioCoachDomain
import PhotosUI
import SwiftUI

/// Clean BYOK-only AI chat harness screen: conversation stream, vision photo picker, and composer.
struct CoachChatView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var store: CoachHarnessStore
    let executor: BioCoachAppToolExecutor

    @State var draft = ""
    @State var showSettings = false
    @State var showThreads = false
    @State var pickerItems: [PhotosPickerItem] = []
    @State var stagedAttachments: [CoachChatAttachment] = []

    let starterPrompts = [
        "Plan my week around my calendar",
        "Analyze my progress, plateaus & PRs",
        "Save my style: RIR 0, 4-8 reps, 3 min rest",
        "Review my sleep, recovery & nutrition",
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
                if !stagedAttachments.isEmpty {
                    stagedAttachmentsBar
                }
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
            .onAppear { store.chatVisible = true }
            .onDisappear {
                store.chatVisible = false
                store.resolveApproval(false)
            }
            .alert("Coach request", isPresented: Binding(
                get: { store.pendingApproval != nil }, set: { _ in }
            )) {
                Button("Allow once") { store.resolveApproval(true) }
                Button("Cancel", role: .cancel) { store.resolveApproval(false) }
            } message: { Text(store.pendingApproval ?? "") }
            .onChange(of: scenePhase) { _, phase in
                guard
                    phase == .active, store.chatVisible,
                    let due = CoachFollowUp.due, due <= Date() else { return }
                Task { await store.refreshProactiveSignals(executor: executor) }
            }
            .onChange(of: pickerItems) { _, items in
                Task { await loadPickedPhotos(items) }
            }
            .onChange(of: store.pendingPromptDraft) { _, _ in consumePendingPrompt() }
            .task {
                consumePendingPrompt()
                await store.load()
                executor.fitNotes.applyTrainingStyle(store.trainingStyle)
                await store.refreshProactiveSignals(executor: executor)
            }
        }
    }

    private func consumePendingPrompt() {
        guard let pending = store.pendingPromptDraft, !pending.isEmpty else { return }
        draft = pending
        store.pendingPromptDraft = nil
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
        let remainingSlots = max(0, Self.maxAttachments - stagedAttachments.count)
        return HStack(spacing: BioSpacing.xs) {
            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: max(1, remainingSlots),
                matching: .images
            ) {
                Image(systemName: "photo.badge.plus")
                    .font(.title3)
                    .foregroundStyle(remainingSlots > 0 ? BioColor.strength : BioColor.slateMist)
                    .frame(width: 34, height: 34)
            }
            .disabled(store.isThinking || remainingSlots == 0)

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
        let hasText = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return (hasText || !stagedAttachments.isEmpty) && !store.isThinking
    }

    static let maxAttachments = 3

    func sendMessage(_ text: String) {
        let payload = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let attachments = stagedAttachments
        guard !payload.isEmpty || !attachments.isEmpty else { return }
        let sentAttachmentIDs = Set(attachments.map(\.id))
        let sentFromDraft = text == draft
        let capturedDraft = draft
        Task {
            await store.send(payload, attachments: attachments, executor: executor) {
                if sentFromDraft, draft == capturedDraft {
                    draft = ""
                }
                stagedAttachments.removeAll { sentAttachmentIDs.contains($0.id) }
            }
        }
    }
}
