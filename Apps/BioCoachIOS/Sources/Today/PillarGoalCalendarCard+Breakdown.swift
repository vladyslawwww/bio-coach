import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension PillarGoalCalendarCard {
    func selectedDayBreakdown(_ day: PillarCalendarDay) -> some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            Divider().padding(.vertical, 2)
            HStack {
                Text(formattedDayHeader(day.date)).font(.subheadline.weight(.semibold))
                if day.metCount == day.pillars.count {
                    Image(systemName: "heart.fill").font(.caption).foregroundStyle(BioColor.longevity)
                }
                Spacer()
                Text("\(day.metCount)/5 met")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ForEach(day.pillars) { detail in
                pillarDetailRow(detail)
            }
        }
    }

    private func pillarDetailRow(_ detail: PillarDayDetail) -> some View {
        let pillar = BioPillar(kind: detail.pillar)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: BioSpacing.sm) {
                pillarRowInfo(detail, pillar: pillar)
                Spacer()
                statusBadge(detail.status, tint: pillar.color)
            }
            VStack(alignment: .leading, spacing: 4) {
                pillarRowInfo(detail, pillar: pillar)
                statusBadge(detail.status, tint: pillar.color)
            }
        }
        .padding(.vertical, 3)
    }

    private func pillarRowInfo(_ detail: PillarDayDetail, pillar: BioPillar) -> some View {
        HStack(spacing: BioSpacing.sm) {
            Image(systemName: pillar.systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(pillar.color)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(detail.pillar.title).font(.caption.weight(.semibold))
                Text("\(detail.actualSummary) · Goal: \(detail.goalSummary)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func statusBadge(_ status: PillarGoalStatus, tint: Color) -> some View {
        Text(status.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(status == .met ? tint.opacity(0.2) : BioColor.surfaceSunken, in: Capsule())
            .foregroundStyle(status == .met || status == .protected ? tint : .secondary)
    }

    func ringCompletionFraction(for day: PillarCalendarDay) -> Double {
        guard !day.isFuture else { return 0 }
        if let focusedPillar {
            switch day.detail(for: focusedPillar)?.status ?? .open {
            case .met, .protected: return 1.0
            case .partial: return 0.5
            case .open: return 0
            }
        }
        let credit = Double(day.metCount + day.protectedCount) + Double(day.partialCount) * 0.5
        return min(1.0, credit / 5.0)
    }

    func ringColor(for day: PillarCalendarDay) -> Color {
        if let focusedPillar {
            return BioPillar(kind: focusedPillar).color
        }
        if day.overallStatus == .met {
            return BioColor.longevity
        }
        if day.overallStatus == .protected {
            return BioColor.consistency
        }
        return BioColor.strength
    }

    func isProtectedDay(_ day: PillarCalendarDay) -> Bool {
        if let focusedPillar {
            return day.detail(for: focusedPillar)?.status == .protected
        }
        return day.overallStatus == .protected
    }

    func dayAccessibilityLabel(_ day: PillarCalendarDay) -> String {
        let base = formattedDayHeader(day.date)
        return day.isToday ? "Today, \(base)" : base
    }

    func dayAccessibilityValue(_ day: PillarCalendarDay) -> String {
        if let focusedPillar, let detail = day.detail(for: focusedPillar) {
            return "\(focusedPillar.title): \(detail.status.label)"
        }
        if day.protectedCount > 0 {
            return "\(day.metCount) of 5 pillars met, \(day.protectedCount) protected"
        }
        return "\(day.metCount) of 5 pillars met"
    }
}
