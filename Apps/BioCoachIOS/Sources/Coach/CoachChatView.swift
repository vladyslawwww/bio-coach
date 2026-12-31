import BioCoachDomain
import PhotosUI
import SwiftUI

/// Clean BYOK-only AI chat harness screen: conversation stream, vision photo picker, and composer.
struct CoachChatView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var store: CoachHarnessStore
    let voice: VoiceInputStore
    let executor: BioCoachAppToolExecutor
    let onOpenSetup: () -> Void

    @FocusState var composing: Bool
    @State var draftsByThread: [UUID?: String] = [:]
    @State var showSettings = false
    @State var showThreads = false
    @State var followsLiveReply = true
    @State private var showSurvey = false
    @State var showCamera = false
    @State var showPhotoLibrary = false
    @State var pickerItems: [PhotosPickerItem] = []
    @State var photosByThread: [UUID?: [CoachChatAttachment]] = [:]

    private var isCovered: Bool {
        showSettings || showThreads || showSurvey || showCamera || showPhotoLibrary
    }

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
                CoachVoiceErrorBanner(voice: voice)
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
                .background(BioColor.canvasPrimary)
            }
            .bioCanvasBackground()
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(composing ? .hidden : .automatic, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showThreads = true } label: {
                        Image(systemName: "sidebar.left")
                    }
                    .accessibilityIdentifier(AccessibilityID.coachThreadsButton)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu("Coach Profile", systemImage: "list.bullet.clipboard") {
                        Button("Coach Survey") { showSurvey = true }
                        Button("Setup & Reassessment", action: onOpenSetup)
                    }
                    .accessibilityIdentifier("coach.survey")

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
            .fullScreenCover(isPresented: $showCamera) {
                CoachCameraCapture { data in
                    showCamera = false
                    if
                        let data, stagedAttachments.count < Self.maxAttachments,
                        let photo = CoachImageEncoder.encodeJPEGAttachment(from: data)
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
            .sheet(isPresented: $showSettings) { CoachSettingsSheet(store: store, voice: voice) }
            .sheet(isPresented: $showSurvey) {
                CoachIntakeView(store: .local) { showSurvey = false }
            }
            .sheet(isPresented: $showThreads) { CoachThreadsSheet(store: store) }
            .modifier(CoachVoiceLifecycle(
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
        draft = draft.isEmpty ? pending : draft + "\n\n" + pending
        store.pendingPromptDraft = nil
    }
}
