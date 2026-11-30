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
                            VStack(alignment: .leading, spacing: 4) {
                                Text("This phone: \(model.preview(for: conflict.local))")
                                    .accessibilityIdentifier(AccessibilityID.backupLocalPreview)
                                Text("Backup: \(model.preview(for: conflict.imported))")
                                    .accessibilityIdentifier(AccessibilityID.backupImportedPreview)
                            }
                            .font(.callout)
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
        case .settings: "Personal settings"
        case .plans:
            if conflict.imported.id.hasPrefix("starter-week:") {
                "Starter week"
            } else if conflict.imported.id.hasPrefix("change:") {
                "Plan history"
            } else {
                "Planned activity"
            }
        case .logs: logTitle(for: conflict.imported.id)
        case .gyms:
            conflict.imported.id.hasPrefix("membership:") ? "Gym membership" : "Gym profile"
        case .equipment:
            conflict.imported.id.hasPrefix("machine-photo:") ? "Equipment photo" : "Equipment"
        case .exercises: "Exercise library"
        }
    }

    private func logTitle(for id: String) -> String {
        if id.hasPrefix("daily-check-in:") {
            "Daily check-in"
        } else if id.hasPrefix("workout:") {
            "Workout log"
        } else if id.hasPrefix("water:") {
            "Water log"
        } else if id.hasPrefix("supplement:") {
            "Supplement log"
        } else if id.hasPrefix("measurement-selection:") {
            "Measurement selection"
        } else if id.hasPrefix("measurement:") {
            "Measurement check-in"
        } else if id.hasPrefix("progress-photo:") {
            "Progress photo"
        } else {
            "Health log"
        }
    }
}
