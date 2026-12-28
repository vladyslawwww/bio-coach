import SwiftUI

extension HealthView {
    var toolsAndRecordsCard: some View {
        BioSurfaceCard {
            Text("Sources & records")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            toolRow(
                title: "Set weekly nutrition targets",
                systemImage: "target",
                accent: BioColor.consistency
            ) { showsNutritionTargets = true }
                .accessibilityIdentifier(AccessibilityID.healthNutritionTargets)
            Divider()
            toolRow(
                title: "Import Fitatu CSV",
                systemImage: "square.and.arrow.down",
                accent: BioColor.physique
            ) { showsFitatuImport = true }
                .accessibilityIdentifier(AccessibilityID.fitatuImportLink)
            Divider()
            toolRow(
                title: "Apple Health and Fitatu Setup",
                systemImage: "heart.text.square.fill",
                accent: BioColor.longevity
            ) { showsSetup = true }
                .accessibilityIdentifier("biocoach.health.openSetup")
            Divider()
            toolRow(
                title: "Measurements and progress photos",
                systemImage: "ruler",
                accent: BioColor.readiness
            ) { showsMeasurements = true }
                .accessibilityIdentifier(AccessibilityID.measurementOpen)
            Divider()
            toolRow(
                title: "View My Data Diagnostics",
                systemImage: "waveform.path.ecg",
                accent: BioColor.strength
            ) { showsDiagnostics = true }
                .accessibilityIdentifier(AccessibilityID.dataDiagnosticsLink)
            Divider()
            NavigationLink {
                PortableBackupView(healthSnapshots: store.repository) {
                    await store.reloadManualCheckInsAfterPortableImport()
                }
            } label: {
                toolRowLabel(
                    title: "Portable Backup",
                    systemImage: "externaldrive.badge.checkmark",
                    accent: BioColor.slateMist
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.backupOpen)
        }
    }

    private func toolRow(
        title: String,
        systemImage: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            toolRowLabel(title: title, systemImage: systemImage, accent: accent)
        }
        .buttonStyle(.plain)
    }

    private func toolRowLabel(
        title: String,
        systemImage: String,
        accent: Color
    ) -> some View {
        HStack(spacing: BioSpacing.sm) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .bioIconBadge(color: accent, size: 32)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(minHeight: 40)
        .contentShape(Rectangle())
    }
}
