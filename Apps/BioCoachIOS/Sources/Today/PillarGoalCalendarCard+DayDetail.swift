import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension PillarGoalCalendarCard {
    func dayCell(_ day: PillarCalendarDay, showWeekday: Bool) -> some View {
        let isSelected = selectedDay?.id == day.id
        let dayNumber = calendar.component(.day, from: day.date)
        return Button {
            selectedDayID = day.id
        } label: {
            VStack(spacing: 3) {
                if showWeekday {
                    Text(shortWeekday(day.date)).font(.caption2).foregroundStyle(.secondary)
                }
                dayRingBadge(day: day, dayNumber: dayNumber, isSelected: isSelected)
                dayIconStrip(for: day)
            }
            .frame(maxWidth: .infinity, minHeight: showWeekday ? 58 : 48)
            .padding(.vertical, 3)
            .background(isSelected ? BioColor.strength.opacity(0.12) : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        // Seven columns cannot fit accessibility sizes. A long press shows the day enlarged instead,
        // and the detail below the grid scales in full.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer {
            Text("\(dayAccessibilityLabel(day)). \(dayAccessibilityValue(day))")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dayAccessibilityLabel(day))
        .accessibilityValue(dayAccessibilityValue(day))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func dayRingBadge(day: PillarCalendarDay, dayNumber: Int, isSelected: Bool) -> some View {
        let fraction = ringCompletionFraction(for: day)
        let ringTint = ringColor(for: day)
        let dash: [CGFloat] = isProtectedDay(day) ? [3, 2] : []
        return ZStack {
            Circle().stroke(Color.secondary.opacity(day.isFuture ? 0.1 : 0.18), lineWidth: 2.2)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    ringTint,
                    style: StrokeStyle(
                        lineWidth: isSelected ? 2.8 : 2.3,
                        lineCap: .round,
                        dash: dash
                    )
                )
                .rotationEffect(.degrees(-90))
            Circle().fill(ringTint.opacity(isSelected ? 0.18 : 0)).padding(2)
            Text("\(dayNumber)")
                .font(.caption2.weight(day.isToday || isSelected ? .bold : .medium).monospacedDigit())
                .foregroundStyle(day.isFuture ? .tertiary : .primary)
        }
        .frame(width: 28, height: 28)
    }

    @ViewBuilder
    func singlePillarGlyph(for day: PillarCalendarDay, pillar: PillarKind) -> some View {
        let status = day.detail(for: pillar)?.status ?? .open
        let tint = BioPillar(kind: pillar).color
        switch status {
        case .met:
            Image(systemName: pillar == .strength ? "dumbbell.fill" : "heart.fill")
                .font(.caption2.bold())
                .foregroundStyle(tint)
        case .partial:
            Image(systemName: "heart")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint.opacity(0.75))
        case .protected:
            Image(systemName: "shield.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint.opacity(0.75))
        case .open:
            Circle().fill(Color.secondary.opacity(0.16)).frame(width: 4, height: 4)
        }
    }
}
