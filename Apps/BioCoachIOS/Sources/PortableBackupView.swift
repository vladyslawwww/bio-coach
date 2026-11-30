import BioCoachPersistence
import SwiftUI
import UniformTypeIdentifiers

private struct PortableBackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw PortableBackupError.invalidArchive
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
private final class PortableBackupViewModel: ObservableObject {
    @Published var includeProgressPhotos = false
    @Published var includeEquipmentPhotos = false
    @Published var isImporting = false
    @Published var isExporting = false
    @Published var document = PortableBackupDocument()
    @Published private(set) var conflicts: [PortableBackup.Conflict] = []
    @Published private(set) var statusMessage: String?
    @Published private(set) var errorMessage: String?
    private let repository = PortableBackupRepository.local
    private let pendingFile = URL.applicationSupportDirectory
        .appending(path: "BioCoach/portable-backup-pending.json")

    func prepareExport() async {
        do {
            let data = try await repository.exportData(
                includeProgressPhotos: includeProgressPhotos,
                includeExercisePhotos: includeEquipmentPhotos
            )
            document = PortableBackupDocument(data: data)
            isExporting = true
            errorMessage = nil
        } catch {
            errorMessage = "Could not prepare the backup. Try again."
        }
    }

    func importFiles(_ result: Result<[URL], any Error>) async {
        switch result {
        case let .success(urls):
            guard let url = urls.first else { return }
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let values = try url.resourceValues(forKeys: [.fileSizeKey])
                guard let size = values.fileSize, size <= PortableBackup.maximumBytes else {
                    throw PortableBackupError.tooLarge
                }
                let data = try Data(contentsOf: url)
                let backup = try PortableBackup.decode(data)
                try persistPending(data)
                do {
                    try await mergePending(backup)
                } catch {
                    errorMessage = "Import paused. Choose the file again to resume; "
                        + "completed records are safely skipped."
                }
            } catch {
                errorMessage = "This backup could not be read. Your saved data is unchanged."
            }
        case .failure:
            errorMessage = "The backup could not be opened. You can try again."
        }
    }

    func resumePendingImport() async {
        guard FileManager.default.fileExists(atPath: pendingFile.path) else { return }
        do {
            let data = try Data(contentsOf: pendingFile)
            let backup = try PortableBackup.decode(data)
            try await mergePending(backup)
        } catch {
            errorMessage = "A previous import paused. Choose the backup file again to resume safely."
        }
    }

    func resolve(_ conflict: PortableBackup.Conflict, keepImported: Bool) async {
        do {
            if keepImported {
                try await repository.useImportedVersion(of: conflict.imported)
            }
            let remaining = conflicts.filter { $0.id != conflict.id }
            if remaining.isEmpty {
                conflicts = []
                try removePending()
                statusMessage = "Import complete."
            } else {
                let backup = try PortableBackup(records: remaining.map(\.imported))
                let data = try backup.encoded(includeProfilePhotos: true, includeExercisePhotos: true)
                try persistPending(data)
                try await reloadConflicts(from: backup)
            }
            errorMessage = nil
        } catch {
            errorMessage = "That choice could not be saved. Your local copy is still available."
        }
    }

    private func mergePending(_ backup: PortableBackup) async throws {
        conflicts = try await repository.merge(backup)
        if conflicts.isEmpty {
            try removePending()
            statusMessage = "Import complete. Local data and new records are ready."
        } else {
            let conflictBackup = try PortableBackup(records: conflicts.map(\.imported))
            let data = try conflictBackup.encoded(includeProfilePhotos: true, includeExercisePhotos: true)
            try persistPending(data)
            statusMessage = "Review the different edits before choosing a copy. "
                + "Your phone's copy stays in use until then."
        }
        errorMessage = nil
    }

    private func reloadConflicts(from backup: PortableBackup) async throws {
        conflicts = try await repository.merge(backup)
    }

    private func persistPending(_ data: Data) throws {
        try FileManager.default.createDirectory(
            at: pendingFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(
            to: pendingFile,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    private func removePending() throws {
        if FileManager.default.fileExists(atPath: pendingFile.path) {
            try FileManager.default.removeItem(at: pendingFile)
        }
    }
}

struct PortableBackupView: View {
    @StateObject private var model = PortableBackupViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section("Export") {
                Toggle("Include progress photos", isOn: $model.includeProgressPhotos)
                    .accessibilityIdentifier(AccessibilityID.backupProgressPhotos)
                Toggle("Include equipment photos", isOn: $model.includeEquipmentPhotos)
                    .accessibilityIdentifier(AccessibilityID.backupEquipmentPhotos)
                Button("Export backup") {
                    Task { await model.prepareExport() }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.backupExport)
                Text("Photos are included only when you turn them on. Bio-Coach does not upload this file.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Import") {
                Button("Choose backup file") { model.isImporting = true }
                    .accessibilityIdentifier(AccessibilityID.backupImport)
                Text("New records are added. Different edits stay on this phone until you choose a copy.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !model.conflicts.isEmpty {
                Section("Review different edits") {
                    ForEach(model.conflicts) { conflict in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(conflictTitle(conflict)).font(.headline)
                            Text(
                                "This record has different edits on this phone and in the backup. "
                                    + "Your phone's copy remains in use until you choose."
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            HStack {
                                Button("Keep this phone") {
                                    Task { await model.resolve(conflict, keepImported: false) }
                                }
                                .accessibilityIdentifier(AccessibilityID.backupKeepLocal)
                                Button("Use backup copy") {
                                    Task { await model.resolve(conflict, keepImported: true) }
                                }
                                .accessibilityIdentifier(AccessibilityID.backupUseImported)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            if let statusMessage = model.statusMessage {
                Text(statusMessage)
                    .font(.callout)
                    .accessibilityIdentifier(AccessibilityID.backupStatus)
            }
            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.backupError)
            }
        }
        .navigationTitle("Portable Backup")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .accessibilityIdentifier(AccessibilityID.backupClose)
            }
        }
        .fileImporter(
            isPresented: $model.isImporting,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            Task { await model.importFiles(result) }
        }
        .fileExporter(
            isPresented: $model.isExporting,
            document: model.document,
            contentType: .json,
            defaultFilename: "BioCoach-Backup"
        ) { _ in }
        .task { await model.resumePendingImport() }
    }

    private func conflictTitle(_ conflict: PortableBackup.Conflict) -> String {
        switch conflict.imported.category {
        case .profile: "Profile answers"
        case .settings: "Settings"
        case .plans: "Plan \(conflict.imported.id)"
        case .logs: "Log \(conflict.imported.id)"
        case .gyms: "Gym \(conflict.imported.id)"
        case .equipment: "Equipment \(conflict.imported.id)"
        case .exercises: "Exercise \(conflict.imported.id)"
        }
    }
}
