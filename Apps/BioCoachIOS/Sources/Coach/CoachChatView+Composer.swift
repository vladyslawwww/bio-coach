import BioCoachCoach
import PhotosUI
import SwiftUI

extension CoachChatView {
    var composerBar: some View {
        VStack(spacing: 6) {
            TextField("Message Coach...", text: $draft, axis: .vertical)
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
                Button { sendMessage(draft) } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title)
                        .frame(width: 44, height: 44)
                }
                .disabled(!canSend)
                .accessibilityLabel("Send")
                .accessibilityIdentifier(AccessibilityID.coachSendButton)
            }
            .font(.caption.weight(.medium))
            .tint(BioColor.strength)
        }
        .padding(8)
        .bioCardChrome(radius: 20)
        .overlay {
            ContainerRelativeShape().strokeBorder(composing ? BioColor.strength : BioColor.strokeSubtle)
                .allowsHitTesting(false)
        }
        .containerShape(.rect(cornerRadius: 20))
        .padding(.horizontal, BioSpacing.sm)
        .padding(.vertical, BioSpacing.xs)
    }

    private var photoButton: some View {
        let available = Self.maxAttachments - stagedAttachments.count
        return PhotosPicker(
            selection: $pickerItems,
            maxSelectionCount: max(1, available),
            matching: .images
        ) {
            Image(systemName: "photo.badge.plus").font(.title3).frame(width: 44, height: 44)
        }
        .disabled(store.isThinking || available <= 0)
        .accessibilityLabel("Attach photos")
    }

    private var modelMenu: some View {
        Menu {
            CoachModelPicker(store: store)
            Divider()
            Button("AI Settings", systemImage: "gearshape") { showSettings = true }
        } label: {
            HStack(spacing: 5) {
                Circle().fill(store.connectionState.tint).frame(width: 8, height: 8)
                Text(store.discoveredModels.first { $0.id == store.model }?.displayName ?? store.model)
                    .lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.down").font(.caption2)
            }
            .padding(8).background(BioColor.surfaceSunken, in: Capsule())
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
            .padding(8).background(BioColor.surfaceSunken, in: Capsule())
        }
        .accessibilityLabel("Reasoning effort")
        .accessibilityValue(store.reasoningEffort.displayName)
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
