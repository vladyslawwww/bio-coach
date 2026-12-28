import BioCoachDomain
import PhotosUI
import SwiftUI

extension BodyMetricsSheet {
    var photoPickerSection: some View {
        Section("Progress Photo (Stored Locally Only)") {
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Label(
                    pendingPhotoData == nil ? "Attach Progress Photo" : "Change Progress Photo",
                    systemImage: "camera.fill"
                )
            }
            if let pendingPhotoData, let preview = UIImage(data: pendingPhotoData) {
                HStack {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 90)
                        .clipShape(.rect(cornerRadius: BioRadius.chip))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ready to save privately on device").font(.caption.weight(.semibold))
                        Button("Remove", role: .destructive) {
                            self.pendingPhotoData = nil
                            selectedPhotoItem = nil
                        }
                        .font(.caption)
                    }
                }
            }
        }
    }

    @ViewBuilder
    var photoGallerySection: some View {
        if !savedPhotoEntries.isEmpty {
            Section("Progress Gallery (\(savedPhotoEntries.count))") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: BioSpacing.sm) {
                        ForEach(savedPhotoEntries, id: \.photoID) { entry in
                            photoThumbnail(entry: entry)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func photoThumbnail(entry: SavedPhotoEntry) -> some View {
        VStack(spacing: 4) {
            if let image = measurements.photoImages[entry.photoID] {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 84, height: 108)
                    .clipShape(.rect(cornerRadius: BioRadius.chip))
            } else {
                Rectangle()
                    .fill(BioColor.surfaceSunken)
                    .frame(width: 84, height: 108)
                    .clipShape(.rect(cornerRadius: BioRadius.chip))
                    .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
            }
            HStack(spacing: 4) {
                Text(entry.date.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Button {
                    Task { await measurements.deletePhoto(entry.photoID, checkInID: entry.checkInID) }
                } label: {
                    Image(systemName: "trash").font(.caption2).foregroundStyle(BioColor.physique)
                }
                .buttonStyle(.plain)
            }
        }
    }

    func loadSelectedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            if let data = try await item.loadTransferable(type: Data.self) {
                pendingPhotoData = data
            }
        } catch {
            measurements.photoImportFailed()
        }
    }

    func saveEntry() async {
        isSaving = true
        defer { isSaving = false }
        let checkInID = UUID()
        let now = Date()
        var photoIDs: [UUID] = []
        if
            let data = pendingPhotoData,
            let savedID = await measurements.savePhoto(data, checkInID: checkInID, capturedAt: now)
        {
            photoIDs.append(savedID)
        }
        let draft = MeasurementEntryDraft(
            id: checkInID,
            date: now,
            weight: parseDecimal(weightText),
            bodyFatPercent: parseDecimal(bodyFatText),
            waist: parseDecimal(waistText),
            hip: parseDecimal(hipText),
            appleHealthWeight: nil,
            photoIDs: photoIDs,
            skippedPhoto: photoIDs.isEmpty
        )
        await measurements.saveCheckIn(draft)
        onSaved(photoIDs.isEmpty ? "Body metrics saved." : "Body metrics & progress photo saved.")
        dismiss()
    }
}
