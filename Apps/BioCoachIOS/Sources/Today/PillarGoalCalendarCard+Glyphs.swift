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
        if !day.isFuture, day.metCount == day.pillars.count {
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
        } else if !day.isFuture, day.protectedCount == day.pillars.count {
            Image(systemName: "shield.fill")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(BioColor.consistency.opacity(0.85))
        } else {
            pillarDotRow(for: day)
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
