import PhotosUI
import SpindleCoach
import SpindleDomain
import SwiftUI
import UIKit

extension CoachChatView {
    var draft: String {
        get { drafts.text[store.activeThread?.id, default: ""] }
        nonmutating set { drafts.text[store.activeThread?.id] = newValue }
    }

    var stagedAttachments: [CoachChatAttachment] {
        get { drafts.photos[store.activeThread?.id, default: []] }
        nonmutating set { drafts.photos[store.activeThread?.id] = newValue }
    }

    var composerBar: some View {
        VStack(spacing: 6) {
            TextField(
                "Ask or change anything",
                text: Binding(get: { draft }, set: { draft = $0 }),
                axis: .vertical
            )
            .textFieldStyle(.plain)
            .lineLimit(1 ... 5)
            .focused($composing)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .accessibilityIdentifier(AccessibilityID.coachInputField)
            HStack(spacing: 6) {
                photoButton
                modelMenu
                effortMenu
                Spacer(minLength: 0)
                voiceButton
                if composing {
                    Button { composing = false } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Dismiss keyboard")
                }
                if isActiveTurnThread {
                    Button {
                        store.activeRunTask?.cancel()
                    } label: {
                        Image(systemName: "stop.circle").font(.title2).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Pause response")
                    .accessibilityIdentifier(AccessibilityID.coachPauseReply)
                }
                Button { sendMessage(draft) } label: {
                    Image(systemName: isActiveTurnThread ? "arrow.turn.down.right" : "arrow.up.circle.fill")
                        .font(.title)
                        .frame(width: 44, height: 44)
                }
                .disabled(!canSend)
                .accessibilityLabel(isActiveTurnThread ? "Steer" : "Send")
                .accessibilityIdentifier(AccessibilityID.coachSendButton)
            }
            .font(.footnote.weight(.medium))
            .tint(SpindlePalette.ink)
        }
        .padding(8)
        .spindleCardChrome(radius: 20)
        .overlay {
            ContainerRelativeShape()
                .strokeBorder(composing ? SpindlePalette.ink : SpindlePalette.strokeSubtle)
                .allowsHitTesting(false)
        }
        .containerShape(.rect(cornerRadius: 20))
        .padding(.horizontal, SpindleSpacing.sm)
        .padding(.vertical, SpindleSpacing.xs)
    }

    private var photoButton: some View {
        let available = Self.maxAttachments - stagedAttachments.count
        return Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take photo", systemImage: "camera") { showCamera = true }
            }
            Button("Choose photos", systemImage: "photo.on.rectangle") { showPhotoLibrary = true }
        } label: {
            Image(systemName: "photo.badge.plus").font(.title3).frame(width: 44, height: 44)
        }
        .disabled(store.isThinking || available <= 0 || voice.phase != .idle)
        .accessibilityLabel("Attach photos")
    }

    private var voiceButton: some View {
        CoachVoiceButton(voice: voice) {
            let threadID = store.activeThread?.id
            composing = false
            voice.toggle(vocabulary: executor.voiceVocabulary()) { text in
                // The first chat gets its ID only once it is created, possibly while recording.
                let threadID = threadID ?? store.activeThread?.id
                let current = drafts.text[threadID, default: ""]
                let separator = current.isEmpty || current.last?.isWhitespace == true ? "" : " "
                drafts.text[threadID] = current + separator + text
            }
        }
    }

    private var modelMenu: some View {
        Menu {
            CoachModelPicker(store: store)
            Divider()
            Button("AI settings", systemImage: "gearshape") { showSettings = true }
        } label: {
            HStack(spacing: 5) {
                Circle().fill(store.connectionState.tint).frame(width: 8, height: 8)
                Text(store.discoveredModels.first { $0.id == store.model }?.displayName ?? store.model)
                    .lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.down").font(.footnote)
            }
            .padding(8).background(SpindlePalette.surfaceSunken, in: Capsule())
        }
        .accessibilityValue(store.connectionState.status)
    }

    private var effortMenu: some View {
        Menu {
            CoachEffortPicker(store: store)
        } label: {
            ViewThatFits {
                Text(store.reasoningEffort == .medium ? "Med" : store.reasoningEffort.displayName)
                    .fixedSize()
                Image(systemName: "brain")
            }
            .padding(8).background(SpindlePalette.surfaceSunken, in: Capsule())
        }
        .accessibilityLabel("Reasoning effort")
        .accessibilityValue(store.reasoningEffort.displayName)
    }

    var isActiveTurnThread: Bool {
        store.isThinking && store.activeTurnThreadID == store.activeThread?.id
    }

    private var canSend: Bool {
        let hasText = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let canSteer = store.acceptsSteering && isActiveTurnThread
        return voice
            .phase == .idle && (hasText || !stagedAttachments.isEmpty) && (!store.isThinking || canSteer)
    }

    static let maxAttachments = 3

    /// - Parameter includesPhotos: False for suggested replies, which promise to send only their own text.
    func sendMessage(_ text: String, includesPhotos: Bool = true) {
        let payload = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let attachments = includesPhotos ? stagedAttachments : []
        guard !payload.isEmpty || !attachments.isEmpty else { return }
        let threadID = store.activeThread?.id
        let sentAttachmentIDs = Set(attachments.map(\.id))
        let sentFromDraft = text == draft
        let capturedDraft = draft
        let clearDraft = {
            if sentFromDraft, drafts.text[threadID, default: ""] == capturedDraft {
                composing = false
                drafts.text[threadID] = nil
            }
            drafts.photos[threadID, default: []].removeAll { sentAttachmentIDs.contains($0.id) }
        }
        Task {
            guard store.activeThread?.id == threadID else { return }
            if store.isThinking {
                guard store.activeTurnThreadID == threadID else { return }
                if await store.queueSteering(payload, attachments: attachments) {
                    clearDraft()
                }
            } else {
                await store.send(
                    payload,
                    attachments: attachments,
                    executor: executor,
                    onAccepted: clearDraft
                )
            }
        }
    }
}
