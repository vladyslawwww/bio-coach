import PhotosUI
import SpindleVision
import SwiftUI

/// Takes a photo of a label and hands back its text. The photo is read on this device and then dropped.
struct LabelScanButton: View {
    let title: LocalizedStringKey
    /// Returns what the user should check or do next.
    let onScan: (LabelScan) -> String

    @State private var showCamera = false
    @State private var picked: PhotosPickerItem?
    @State private var photo: Data?
    @State private var outcome: String?

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            HStack(spacing: SpindleSpacing.sm) {
                Button(title, systemImage: "text.viewfinder") { showCamera = true }
                    .buttonStyle(SpindleSecondaryButtonStyle())
                PhotosPicker("Choose a photo", selection: $picked, matching: .images)
                    .font(.subheadline)
                    .foregroundStyle(SpindlePalette.ink)
                    .buttonStyle(SpindleTextButtonStyle())
            }
            .disabled(isReading)
            if isReading {
                HStack {
                    ProgressView()
                    Text("Reading the label. The first time can take half a minute.")
                }
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
            } else if let outcome {
                Text(outcome).font(.footnote).foregroundStyle(SpindlePalette.ink)
            }
        }
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .task { await LabelReader().prepare() }
        .task(id: photo) { await readPhoto() }
        .task(id: picked) { await loadPicked() }
        .fullScreenCover(isPresented: $showCamera) {
            CameraCapture { data in
                showCamera = false
                outcome = nil
                photo = data
            }
            .ignoresSafeArea()
        }
    }

    private var isReading: Bool {
        photo != nil || picked != nil
    }

    private func loadPicked() async {
        guard let item = picked else { return }
        outcome = nil
        do {
            photo = try await item.loadTransferable(type: Data.self)
        } catch {
            photo = nil
        }
        if photo == nil {
            outcome = Self.unreadable
        }
        picked = nil
    }

    private static let unreadable = "That photo could not be read. Try again in better light."

    private func readPhoto() async {
        guard let taken = photo else { return }
        let message: String
        do {
            let scan = try await LabelReader().read(taken)
            guard !Task.isCancelled else { return }
            message = onScan(scan)
        } catch {
            message = Self.unreadable
        }
        outcome = message
        photo = nil
        AccessibilityNotification.Announcement(message).post()
    }
}
