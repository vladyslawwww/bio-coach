import PhotosUI
import SpindleVision
import SwiftUI

/// Takes a photo of a label and hands back its text. The photo is read on this device and then dropped.
struct LabelScanButton: View {
    let title: LocalizedStringKey
    /// Runs when a photo is taken or chosen, before it loads, so later edits can be told apart.
    var onStart: () -> Void = {}
    /// Returns what the user should check or do next.
    let onScan: (LabelScan) -> String

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showCamera = false
    @State private var picked: PhotosPickerItem?
    @State private var photo: Data?
    @State private var outcome: String?

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            let actions = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: SpindleSpacing.sm))
                : AnyLayout(HStackLayout(spacing: SpindleSpacing.sm))
            actions {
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
                onStart()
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
        onStart()
        let data: Data?
        do {
            data = try await item.loadTransferable(type: Data.self)
        } catch {
            data = nil
        }
        guard !Task.isCancelled else { return }
        picked = nil
        photo = data
        if data == nil {
            report(Self.unreadable)
        }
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
            guard !Task.isCancelled else { return }
            message = Self.unreadable
        }
        photo = nil
        report(message)
    }

    private func report(_ message: String) {
        outcome = message
        AccessibilityNotification.Announcement(message).post()
    }
}
