import BioCoachPersistence
import SwiftUI

struct PortableBackupConflictReviewSection: View {
    let conflicts: [PortableBackup.Conflict]
    let preview: (PortableBackup.Record) -> String
    let onResolve: (PortableBackup.Conflict, Bool) -> Void

    var body: some View {
        Section("Review different edits") {
            ForEach(conflicts) { conflict in
                PortableBackupConflictRow(
                    conflict: conflict,
                    localPreview: preview(conflict.local),
                    importedPreview: preview(conflict.imported),
                    onResolve: { keepImported in onResolve(conflict, keepImported) }
                )
            }
        }
    }
}

private struct PortableBackupConflictRow: View {
    let conflict: PortableBackup.Conflict
    let localPreview: String
    let importedPreview: String
    let onResolve: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(portableBackupConflictTitle(for: conflict)).font(.headline)
            Text(
                "This record has different edits on this phone and in the backup. "
                    + "Your phone's copy remains in use until you choose."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text("This phone: \(localPreview)")
                    .accessibilityIdentifier(AccessibilityID.backupLocalPreview)
                Text("Backup: \(importedPreview)")
                    .accessibilityIdentifier(AccessibilityID.backupImportedPreview)
            }
            .font(.callout)
            HStack {
                Button("Keep this phone") { onResolve(false) }
                    .accessibilityIdentifier(AccessibilityID.backupKeepLocal)
                Button("Use backup copy") { onResolve(true) }
                    .accessibilityIdentifier(AccessibilityID.backupUseImported)
            }
        }
        .padding(.vertical, 4)
    }
}
