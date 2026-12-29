import BioCoachDomain
import PhotosUI
import SwiftUI

/// Clean BYOK-only AI chat harness screen: conversation stream, vision photo picker, and composer.
struct CoachChatView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var store: CoachHarnessStore
    let executor: BioCoachAppToolExecutor

    @FocusState var composing: Bool
    @State var draft = ""
    @State var showSettings = false
    @State var showThreads = false
    @State var pickerItems: [PhotosPickerItem] = []
    @State var stagedAttachments: [CoachChatAttachment] = []

    let starterPrompts = [
        "Plan my week around my calendar",
        "Analyze my progress, plateaus & PRs",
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
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded { composing = false })
                    .scrollDismissesKeyboard(.interactively)
                if !stagedAttachments.isEmpty {
                    stagedAttachmentsBar
                }
                composerBar
            }
            .bioCanvasBackground()
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { composing = false }
                }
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
                            thinkingIndicator.id("activity")
                        }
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
