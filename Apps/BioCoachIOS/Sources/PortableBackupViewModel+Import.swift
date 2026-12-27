import BioCoachPersistence
import Foundation

extension PortableBackupViewModel {
    func importFiles(_ result: Result<[URL], any Error>) async {
        guard case let .success(urls) = result else {
            errorMessage = "The backup could not be opened. You can try again."
            return
        }
        guard let url = urls.first else { return }
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        await importBackup(at: url)
    }

    private func importBackup(at url: URL) async {
        let backup: PortableBackup
        do {
            backup = try decodeAndStageBackup(at: url)
        } catch PortableBackupError.tooLarge {
            errorMessage = "This backup is larger than Bio-Coach supports. Your saved data is unchanged."
            return
        } catch {
            errorMessage = "This backup could not be read. Your saved data is unchanged."
            return
        }
        do {
            try await mergePending(backup)
        } catch {
            await onImportComplete()
            errorMessage = "Import paused. Choose the file again to resume; "
                + "completed records are safely skipped."
        }
    }

    private func decodeAndStageBackup(at url: URL) throws -> PortableBackup {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values.fileSize, size > PortableBackup.maximumBytes {
            throw PortableBackupError.tooLarge
        }
        let data = try readLimitedData(from: url)
        let backup = try PortableBackup.decode(data)
        try persistPending(data)
        return backup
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

    func mergePending(_ backup: PortableBackup) async throws {
        conflicts = try await repository.merge(backup)
        if conflicts.isEmpty {
            try removePending()
            statusMessage = "Import complete. Local data and new records are ready. "
                + "Reconnect Apple Health, Fitatu, Calendar, and AI providers on this device if needed."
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
}
