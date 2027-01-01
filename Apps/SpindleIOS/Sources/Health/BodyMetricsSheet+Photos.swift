import PhotosUI
import SpindleDomain
import SwiftUI

extension BodyMetricsSheet {
    var photoPickerSection: some View {
        let pickerTitle = pendingPhotoData == nil ? "Attach Progress Photo" : "Change Progress Photo"
        return Section("Progress photo (stored locally only)") {
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Label(pickerTitle, systemImage: "camera.fill")
            }
            if isLoadingPhoto {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Loading selected photo...").font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                }
            }
            if let pendingPhotoData, let preview = UIImage(data: pendingPhotoData) {
                HStack {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 90)
                        .clipShape(.rect(cornerRadius: SpindleRadius.chip))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ready to save privately on device").font(.footnote.weight(.semibold))
                        Button("Remove", role: .destructive) {
                            photoLoadToken += 1
                            isLoadingPhoto = false
                            self.pendingPhotoData = nil
                            selectedPhotoItem = nil
                        }
                        .font(.footnote)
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
                    HStack(spacing: SpindleSpacing.sm) {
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
                    .clipShape(.rect(cornerRadius: SpindleRadius.chip))
            } else {
                Rectangle()
                    .fill(SpindlePalette.surfaceSunken)
                    .frame(width: 84, height: 108)
                    .clipShape(.rect(cornerRadius: SpindleRadius.chip))
                    .overlay { Image(systemName: "photo").foregroundStyle(SpindlePalette.inkMuted) }
            }
            HStack(spacing: 4) {
                Text(entry.date.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
                Button {
                    Task { await measurements.deletePhoto(entry.photoID, checkInID: entry.checkInID) }
                } label: {
                    Image(systemName: "trash").font(.footnote).foregroundStyle(SpindlePalette.ink)
                }
                .buttonStyle(.plain)
            }
        }
    }

    func loadSelectedPhoto(_ item: PhotosPickerItem?) async {
        photoLoadToken += 1
        let expectedToken = photoLoadToken
        guard let item else {
            isLoadingPhoto = false
            return
        }
        pendingPhotoData = nil
        isLoadingPhoto = true
        defer {
            if photoLoadToken == expectedToken {
                isLoadingPhoto = false
            }
        }
        do {
            if let data = try await item.loadTransferable(type: Data.self), photoLoadToken == expectedToken {
                pendingPhotoData = data
            }
        } catch {
            if photoLoadToken == expectedToken {
                measurements.photoImportFailed()
            }
        }
    }

    func saveEntry() async {
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        guard let values = parsedMeasurements() else { return }
        let checkInID = UUID()
        let now = health.now()
        var stagedPhotoID: UUID?
        if let data = pendingPhotoData {
            guard let savedID = await measurements.savePhoto(data, checkInID: checkInID, capturedAt: now)
            else {
                saveError = measurements.status ?? "Photo could not be saved."
                return
            }
            stagedPhotoID = savedID
        }
        let photoIDs = stagedPhotoID.map { [$0] } ?? []
        let draft = MeasurementEntryDraft(
            id: checkInID,
            date: now,
            values: values,
            appleHealthWeight: nil,
            photoIDs: photoIDs,
            skippedPhoto: photoIDs.isEmpty,
            tapeMethod: appliedTapeMethod
        )
        guard await measurements.saveCheckIn(draft) else {
            if let stagedPhotoID {
                await measurements.rollbackStagedPhoto(stagedPhotoID)
            }
            saveError = measurements.status ?? "Could not save measurements."
            return
        }
        onSaved(photoIDs.isEmpty ? "Measurements saved." : "Measurements and photo saved.")
        dismiss()
    }
}
