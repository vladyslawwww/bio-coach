import BioCoachPersistence
import SwiftUI
import UniformTypeIdentifiers

struct PortableBackupView: View {
    @StateObject private var model: PortableBackupViewModel
    @Environment(\.dismiss) private var dismiss

    init(
        healthSnapshots: any HealthSnapshotRepositoryProtocol,
        onImportComplete: @escaping () async -> Void
    ) {
        _model = StateObject(wrappedValue: PortableBackupViewModel(
            healthSnapshots: healthSnapshots,
            onImportComplete: onImportComplete
        ))
    }

    var body: some View {
        List {
            PortableBackupExportSection(
                includeProgressPhotos: $model.includeProgressPhotos,
                includeEquipmentPhotos: $model.includeEquipmentPhotos
            ) {
                Task { await model.prepareExport() }
            }
            PortableBackupImportSection {
                model.isImporting = true
            }
            if !model.conflicts.isEmpty {
                PortableBackupConflictReviewSection(
                    conflicts: model.conflicts,
                    preview: model.preview(for:)
                ) { conflict, keepImported in
                    Task { await model.resolve(conflict, keepImported: keepImported) }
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
}
