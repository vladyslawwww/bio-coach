import PhotosUI
import SpindleDomain
import SwiftUI

/// Clean BYOK-only AI chat harness screen: conversation stream, vision photo picker, and composer.
struct ClewChatView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var store: ClewHarnessStore
    let voice: VoiceInputStore
    let executor: SpindleAppToolExecutor
    let drafts: ClewChatDrafts
    let onOpenSetup: () -> Void

    @FocusState var composing: Bool
    @State var showSettings = false
    @State var showThreads = false
    @State var followsLiveReply = true
    @State private var showSurvey = false
    @State var showCamera = false
    @State var showPhotoLibrary = false
    @State var pickerItems: [PhotosPickerItem] = []

    private var isCovered: Bool {
        showSettings || showThreads || showSurvey || showCamera || showPhotoLibrary
    }

    let starterPrompts = [
        "Plan my week around my calendar",
        "Where am I stuck in training?",
        "What changed in my sleep this week?",
    ]

    var body: some View {
        VStack(spacing: 0) {
            if let error = store.errorMessage {
                SpindleStatusBanner(
                    message: error,
                    systemImage: "exclamationmark.triangle"
                )
                .padding(.horizontal, SpindleSpacing.md)
                .padding(.top, SpindleSpacing.xs)
            }
            ClewVoiceErrorBanner(voice: voice)
            conversationBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded { composing = false })
                .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if !stagedAttachments.isEmpty {
                    stagedAttachmentsBar
                }
                composerBar
            }
            .background(SpindlePalette.canvasPrimary)
        }
        .spindleCanvasBackground()
        .navigationTitle("Clew")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("New chat", systemImage: "square.and.pencil") { store.startNewThread() }
                    .accessibilityIdentifier(AccessibilityID.clewNewChatButton)
                Menu("More", systemImage: "ellipsis") {
                    Button("Past chats") { showThreads = true }
                        .accessibilityIdentifier(AccessibilityID.clewThreadsButton)
                    Button("Clew settings") { showSettings = true }
                        .accessibilityIdentifier(AccessibilityID.clewSettingsButton)
                    Button("What Clew knows about you") { showSurvey = true }
                    Button("Setup", action: onOpenSetup)
                }
                .accessibilityIdentifier(AccessibilityID.clewMoreMenu)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            ClewCameraCapture { data in
                showCamera = false
                if
                    let data, stagedAttachments.count < Self.maxAttachments,
                    let photo = ClewImageEncoder.encodeJPEGAttachment(from: data)
                {
                    stagedAttachments.append(photo)
                }
            }
            .ignoresSafeArea()
        }
        .photosPicker(
            isPresented: $showPhotoLibrary,
            selection: $pickerItems,
            maxSelectionCount: max(1, Self.maxAttachments - stagedAttachments.count),
            matching: .images
        )
        .sheet(isPresented: $showSettings) { ClewSettingsSheet(store: store, voice: voice) }
        .sheet(isPresented: $showSurvey) {
            ClewIntakeView(store: .local) { showSurvey = false }
        }
        .sheet(isPresented: $showThreads) { ClewThreadsSheet(store: store) }
        .modifier(ClewVoiceLifecycle(
            voice: voice, isCovered: isCovered, threadID: store.activeThread?.id
        ))
        .onAppear { store.chatVisible = true }
        .onDisappear { store.chatVisible = false }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, let threadID = store.activeTurnThreadID {
                Task { await store.saveDraftIfNeeded(threadID: threadID) }
            }
            guard
                phase == .active, store.chatVisible,
                let due = ClewFollowUp.due, due <= Date() else { return }
            Task { await store.refreshProactiveSignals(executor: executor) }
        }
        .onChange(of: pickerItems) { _, items in
            Task { await loadPickedPhotos(items) }
        }
        .onChange(of: store.hasLoadedRecords) {
            Task { await store.refreshProactiveSignals(executor: executor) }
        }
        .onChange(of: store.pendingPromptDraft) { _, _ in consumePendingPrompt() }
        .task(id: store.openedPatternID) {
            if store.openedPatternID != nil {
                await store.refreshProactiveSignals(executor: executor)
            }
        }
        .task {
            consumePendingPrompt()
            await store.load()
            executor.fitNotes.applyTrainingStyle(store.trainingStyle)
            await store.refreshProactiveSignals(executor: executor)
        }
    }

    private func consumePendingPrompt() {
        guard let pending = store.pendingPromptDraft, !pending.isEmpty else { return }
        draft = draft.isEmpty ? pending : draft + "\n\n" + pending
        store.pendingPromptDraft = nil
    }
}
