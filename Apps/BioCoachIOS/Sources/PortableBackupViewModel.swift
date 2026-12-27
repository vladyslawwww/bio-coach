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
    static let importCompleteMessage = "Import complete. Local data and new records are ready. "
        + "Reconnect Apple Health, Fitatu, Calendar, and AI providers on this device if needed."

    @Published var includeProgressPhotos = false
    @Published var includeEquipmentPhotos = false
    @Published var isImporting = false
    @Published var isExporting = false
    @Published var document = PortableBackupDocument()
    @Published var conflicts: [PortableBackup.Conflict] = []
    @Published var statusMessage: String?
    @Published var errorMessage: String?
    let repository: PortableBackupRepository
    let onImportComplete: () async -> Void
    let pendingFile = URL.applicationSupportDirectory
        .appending(path: "BioCoach/portable-backup-pending.json")

    init(
        healthSnapshots: any HealthSnapshotRepositoryProtocol,
        onImportComplete: @escaping () async -> Void
    ) {
        repository = PortableBackupRepository.local(healthSnapshots: healthSnapshots)
        self.onImportComplete = onImportComplete
    }
}
