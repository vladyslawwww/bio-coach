import SwiftUI

extension DashboardView {
    var dashboardHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("GOOD TO SEE YOU")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                Text("Today")
                    .font(.largeTitle.bold())
            }
            Spacer()
            Button {
                sensorySafeMode.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: sensorySafeMode ? "leaf.fill" : "leaf")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BioColor.longevity)
                    if sensorySafeMode {
                        Text("Calm")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(BioColor.longevity)
                    }
                }
            }
            .buttonStyle(.plain)
            .bioFloatingGlassPill()
            .accessibilityLabel("Sensory Safe Mode")
            .accessibilityValue(sensorySafeMode ? "On" : "Off")
            .accessibilityIdentifier("biocoach.settings.sensorySafeMode")
        }
        .accessibilityIdentifier(AccessibilityID.rootTitle)
    }

    var dailyHero: some View {
        VStack(alignment: .leading, spacing: BioSpacing.lg) {
            HStack(alignment: .center, spacing: BioSpacing.md) {
                BioMomentumArc(scores: scores, size: 108)
                VStack(alignment: .leading, spacing: BioSpacing.xs) {
                    Text((hasSavedCheckIn ? "Checked in" : "Daily momentum").uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(1.0)
                        .foregroundStyle(BioColor.physique)
                    Text(hasSavedCheckIn ? "Check-in saved" : "Start with one small win")
                        .font(.title2.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    Text(
                        hasSavedCheckIn
                            ? "Edit today's check-in anytime."
                            : "Takes less than a minute."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(spacing: BioSpacing.sm) {
                actionControls
                Button {
                    selectedTab = 2
                } label: {
                    Label("Open Minimum Viable Session", systemImage: "bolt.heart.fill")
                }
                .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.strength))
                .accessibilityIdentifier("biocoach.today.minimumViableSession")
            }
        }
        .padding(BioSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome(
            radius: BioRadius.hero,
            tint: sensorySafeMode ? nil : BioColor.physique
        )
    }
}
