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
    @Environment(\.openURL) private var openURL
    @State private var showCamera = false
    @State private var isDenied = false
    #if DEBUG
        @State private var scriptedScans = 0
    #endif
    @State private var picked: PhotosPickerItem?
    @State private var photo: Data?
    @State private var outcome: String?

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            let actions = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: SpindleSpacing.sm))
                : AnyLayout(HStackLayout(spacing: SpindleSpacing.sm))
            actions {
                Button(title, systemImage: "text.viewfinder") { Task { await openCamera() } }
                    .buttonStyle(SpindleSecondaryButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.labelScan)
                PhotosPicker("Choose a photo", selection: $picked, matching: .images)
                    .font(.subheadline)
                    .foregroundStyle(SpindlePalette.ink)
                    .buttonStyle(SpindleTextButtonStyle())
            }
            .disabled(isReading)
            if isDenied {
                Text("Spindle can't use the camera. Allow it in iOS settings, or choose a photo.")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.ink)
                if let settings = URL(string: UIApplication.openSettingsURLString) {
                    Button("Open iOS settings") { openURL(settings) }
                        .buttonStyle(SpindleTextButtonStyle())
                }
            }
            if isReading {
                HStack {
                    ProgressView()
                    Text("Reading the label. The first time can take half a minute.")
                }
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
            } else if let outcome {
                Text(outcome).font(.footnote).foregroundStyle(SpindlePalette.ink)
                    .accessibilityIdentifier(AccessibilityID.labelScanResult)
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

    private func openCamera() async {
        #if DEBUG
            if let scan = AppLaunchScenario.fixtureLabel(afterScans: scriptedScans) {
                scriptedScans += 1
                onStart()
                return report(onScan(scan))
            }
        #endif
        isDenied = await !CameraAccess.request()
        showCamera = !isDenied
    }

    private var isReading: Bool {
        photo != nil || picked != nil
    }

    private func loadPicked() async {
        guard let item = picked else { return }
        outcome = nil
        isDenied = false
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
