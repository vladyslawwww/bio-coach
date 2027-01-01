import OSLog
import SpindlePersistence
import SwiftUI
import UniformTypeIdentifiers

extension AppBackupStore {
    static var app: AppBackupStore? {
        Bundle.main.bundleIdentifier.map { AppBackupStore(settingsDomain: $0) }
    }

    /// Runs before any store opens its files. Returns true when a failed restore still waits for a launch.
    static func restorePreparedBackup() -> Bool {
        do {
            _ = try app?.applyPendingRestore()
        } catch {
            Logger(subsystem: "io.github.vladyslawwww.spindle", category: "backup")
                .error("Restore failed: \(error.localizedDescription, privacy: .public)")
        }
        return app?.hasPendingRestore == true
    }
}

struct BackupFile: FileDocument {
    static let readableContentTypes = [UTType.data]
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw AppBackupError.notABackup }
        self.data = data
    }

    func fileWrapper(configuration _: WriteConfiguration) -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Saves everything to one file, and replaces everything from one.
struct BackupSection: View {
    private struct Restore {
        let data: Data
        let date: Date
    }

    @State private var backup: BackupFile?
    @State private var restore: Restore?
    @State private var showsExporter = false
    @State private var showsImporter = false
    @State private var showsConfirmation = false
    @State private var showsPendingRestore = false
    @State private var isWorking = false
    @State private var message: String?

    private var fileName: String {
        "Spindle \(Date.now.formatted(.iso8601.year().month().day())).spindlebackup"
    }

    var body: some View {
        Section {
            Button("Save a backup") { Task { await makeBackup() } }
                .fileExporter(
                    isPresented: $showsExporter,
                    document: backup,
                    contentType: .data,
                    defaultFilename: fileName
                ) { finishExport($0) }
            Button("Restore from a backup") { showsImporter = true }
                .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.data]) { result in
                    Task { await readBackup(result) }
                }
                .confirmationDialog(
                    "Replace everything in Spindle?",
                    isPresented: $showsConfirmation,
                    titleVisibility: .visible,
                    presenting: restore
                ) { restore in
                    Button("Replace my data", role: .destructive) { Task { await prepare(restore) } }
                } message: { restore in
                    Text(
                        "This brings back \(restore.date.formatted(date: .long, time: .shortened)). "
                            + "Anything logged since then is lost."
                    )
                }
        } header: {
            Text("Backup")
        } footer: {
            Text(
                "One file with your logs, chats, photos and settings, without API keys. "
                    + "It isn’t encrypted, so keep it private."
            )
        }
        .disabled(isWorking)
        .pendingRestoreCover(isPresented: $showsPendingRestore)
        .alert(message ?? "", isPresented: Binding(
            get: { message != nil },
            set: {
                if !$0 {
                    message = nil
                }
            }
        )) {}
    }

    private func makeBackup() async {
        await work(failure: "Could not make the backup. Try again.") { store in
            backup = try await Task.detached { try BackupFile(data: store.export(at: .now)) }.value
            showsExporter = true
        }
    }

    private func finishExport(_ result: Result<URL, any Error>) {
        backup = nil
        message = switch result {
        case .success: "Backup saved."
        case .failure: "Could not save the backup. Try again."
        }
    }

    private func readBackup(_ result: Result<URL, any Error>) async {
        await work(failure: "That file isn’t a Spindle backup. Nothing was changed.") { store in
            let url = try result.get()
            restore = try await Task.detached {
                let hasAccess = url.startAccessingSecurityScopedResource()
                defer {
                    if hasAccess {
                        url.stopAccessingSecurityScopedResource()
                    }
                }
                let data = try Data(contentsOf: url)
                return try Restore(data: data, date: store.read(data).createdAt)
            }.value
            showsConfirmation = true
        }
    }

    private func prepare(_ restore: Restore) async {
        await work(failure: "Could not prepare the backup. Nothing was changed.") { store in
            try await Task.detached { try store.prepareRestore(restore.data) }.value
            self.restore = nil
            showsPendingRestore = true
        }
    }

    private func work(failure: String, _ action: (AppBackupStore) async throws -> Void) async {
        guard let store = AppBackupStore.app else { return }
        isWorking = true
        message = nil
        defer { isWorking = false }
        do {
            try await action(store)
        } catch {
            message = failure
        }
    }
}
