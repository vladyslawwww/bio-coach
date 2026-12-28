import BioCoachDomain
import PhotosUI
import SwiftUI

extension CoachChatView {
    var stagedAttachmentsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: BioSpacing.xs) {
                ForEach(stagedAttachments) { item in
                    stagedThumbnail(item)
                }
            }
            .padding(.horizontal, BioSpacing.md)
            .padding(.top, BioSpacing.xs)
        }
    }

    @ViewBuilder
    private func stagedThumbnail(_ item: CoachChatAttachment) -> some View {
        if let thumbnail = CoachImageEncoder.thumbnailView(from: item) {
            ZStack(alignment: .topTrailing) {
                thumbnail
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(.rect(cornerRadius: BioRadius.chip))
                Button {
                    stagedAttachments.removeAll { $0.id == item.id }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.white, BioColor.physique)
                }
                .offset(x: 4, y: -4)
            }
        }
    }

    func loadPickedPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        var loaded: [CoachChatAttachment] = []
        for item in items {
            if let attachment = await encodePhotoItem(item) {
                loaded.append(attachment)
            }
        }
        stagedAttachments.append(contentsOf: loaded)
        pickerItems = []
    }

    func messageAttachmentStrip(_ attachments: [CoachChatAttachment]) -> some View {
        HStack(spacing: 6) {
            ForEach(attachments) { item in
                if let thumbnail = CoachImageEncoder.thumbnailView(from: item) {
                    thumbnail
                        .resizable()
                        .scaledToFill()
                        .frame(width: 96, height: 96)
                        .clipShape(.rect(cornerRadius: BioRadius.chip))
                }
            }
        }
    }

    var thinkingIndicator: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Thinking...").font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 6)
    }

    private func encodePhotoItem(_ item: PhotosPickerItem) async -> CoachChatAttachment? {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { return nil }
            return CoachImageEncoder.encodeJPEGAttachment(from: data)
        } catch {
            return nil
        }
    }
}
