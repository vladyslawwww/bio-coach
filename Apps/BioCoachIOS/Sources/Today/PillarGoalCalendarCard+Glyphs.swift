import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension PillarGoalCalendarCard {
    @ViewBuilder
    func dayIconStrip(for day: PillarCalendarDay) -> some View {
        if let focusedPillar {
            singlePillarGlyph(for: day, pillar: focusedPillar).frame(height: 11)
        } else {
            allPillarsGlyph(for: day).frame(height: 11)
        }
    }

    @ViewBuilder
    private func allPillarsGlyph(for day: PillarCalendarDay) -> some View {
        switch day.isFuture ? .open : day.overallStatus {
        case .met:
            HStack(spacing: 2) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(BioColor.longevity)
                if day.habitHits["training"] == true {
                    Image(systemName: "dumbbell.fill")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(BioColor.strength)
                }
            }
        case .protected where day.protectedCount == day.pillars.count:
            Image(systemName: "shield.fill")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(BioColor.consistency.opacity(0.85))
        case .protected, .partial, .open:
            pillarDotRow(for: day)
        }
    }

    @ViewBuilder
    private func singlePillarGlyph(for day: PillarCalendarDay, pillar: PillarKind) -> some View {
        let status = day.detail(for: pillar)?.status ?? .open
        let tint = BioPillar(kind: pillar).color
        switch status {
        case .met:
            Image(systemName: pillar == .strength ? "dumbbell.fill" : "heart.fill")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(tint)
        case .partial:
            Image(systemName: "heart")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(tint.opacity(0.75))
        case .protected:
            Image(systemName: "shield.fill")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(tint.opacity(0.75))
        case .open:
            Circle().fill(Color.secondary.opacity(0.16)).frame(width: 4, height: 4)
        }
    }

    private func pillarDotRow(for day: PillarCalendarDay) -> some View {
        HStack(spacing: 2) {
            ForEach(day.pillars) { detail in
                pillarDot(status: detail.status, tint: BioPillar(kind: detail.pillar).color)
            }
        }
    }

    @ViewBuilder
    private func pillarDot(status: PillarGoalStatus, tint: Color) -> some View {
        switch status {
        case .met: Circle().fill(tint).frame(width: 4.5, height: 4.5)
        case .partial: Circle().fill(tint.opacity(0.45)).frame(width: 4.5, height: 4.5)
        case .protected: Circle().strokeBorder(tint, lineWidth: 1.1).frame(width: 4.5, height: 4.5)
        case .open: Circle().fill(Color.secondary.opacity(0.16)).frame(width: 4.5, height: 4.5)
        }
    }
}
