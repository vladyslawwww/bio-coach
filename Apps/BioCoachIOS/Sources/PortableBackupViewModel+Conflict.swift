import BioCoachPersistence

extension PortableBackupViewModel {
    func resolve(_ conflict: PortableBackup.Conflict, keepImported: Bool) async {
        do {
            if keepImported {
                try await repository.useImportedVersion(of: conflict.imported)
            }
            let remaining = conflicts.filter { $0.id != conflict.id }
            if remaining.isEmpty {
                conflicts = []
                try removePending()
                statusMessage = Self.importCompleteMessage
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

    func reloadConflicts(from backup: PortableBackup) async throws {
        conflicts = try await repository.merge(backup)
    }
}
