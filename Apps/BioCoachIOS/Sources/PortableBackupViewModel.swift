import BioCoachPersistence
import SwiftUI
import UniformTypeIdentifiers

struct PortableBackupDocument: FileDocument {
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
final class PortableBackupViewModel: ObservableObject {
    @Published var includeProgressPhotos = false
    @Published var includeEquipmentPhotos = false
    @Published var isImporting = false
    @Published var isExporting = false
    @Published var document = PortableBackupDocument()
    @Published private(set) var conflicts: [PortableBackup.Conflict] = []
    @Published private(set) var statusMessage: String?
    @Published private(set) var errorMessage: String?
    private let repository: PortableBackupRepository
    private let onImportComplete: () async -> Void
    private let pendingFile = URL.applicationSupportDirectory
        .appending(path: "BioCoach/portable-backup-pending.json")

    init(
        healthSnapshots: any HealthSnapshotRepositoryProtocol,
        onImportComplete: @escaping () async -> Void
    ) {
        repository = PortableBackupRepository.local(healthSnapshots: healthSnapshots)
        self.onImportComplete = onImportComplete
    }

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
                if let size = values.fileSize, size > PortableBackup.maximumBytes {
                    throw PortableBackupError.tooLarge
                }
                let data = try readLimitedData(from: url)
                let backup = try PortableBackup.decode(data)
                try persistPending(data)
                do {
                    try await mergePending(backup)
                } catch {
                    await onImportComplete()
                    errorMessage = "Import paused. Choose the file again to resume; "
                        + "completed records are safely skipped."
                }
            } catch PortableBackupError.tooLarge {
                errorMessage = "This backup is larger than Bio-Coach supports. Your saved data is unchanged."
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
            let data = try readLimitedData(from: pendingFile)
            let backup = try PortableBackup.decode(data)
            try await mergePending(backup)
        } catch {
            await onImportComplete()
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
            await onImportComplete()
            errorMessage = nil
        } catch {
            await onImportComplete()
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
        await onImportComplete()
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

    private func readLimitedData(from url: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        var data = Data()
        while data.count <= PortableBackup.maximumBytes {
            let remaining = PortableBackup.maximumBytes + 1 - data.count
            guard let chunk = try handle.read(upToCount: min(64 * 1024, remaining)), !chunk.isEmpty else {
                break
            }
            data.append(chunk)
        }
        try handle.close()
        guard data.count <= PortableBackup.maximumBytes else { throw PortableBackupError.tooLarge }
        return data
    }
}
