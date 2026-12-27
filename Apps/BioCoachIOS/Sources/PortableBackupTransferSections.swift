import SwiftUI

struct PortableBackupExportSection: View {
    @Binding var includeProgressPhotos: Bool
    @Binding var includeEquipmentPhotos: Bool
    let onExport: () -> Void

    var body: some View {
        Section("Export") {
            Toggle("Include progress photos", isOn: $includeProgressPhotos)
                .accessibilityIdentifier(AccessibilityID.backupProgressPhotos)
            Toggle("Include equipment photos", isOn: $includeEquipmentPhotos)
                .accessibilityIdentifier(AccessibilityID.backupEquipmentPhotos)
            Button("Export backup", action: onExport)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.backupExport)
            Text("Photos are included only when you turn them on. Bio-Coach does not upload this file.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct PortableBackupImportSection: View {
    let onImport: () -> Void

    var body: some View {
        Section("Import") {
            Button("Choose backup file", action: onImport)
                .accessibilityIdentifier(AccessibilityID.backupImport)
            Text("New records are added. Different edits stay on this phone until you choose a copy.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
