import BioCoachDomain
import SwiftUI

extension CalendarPlanView {
    var weekRail: some View {
        let calendar = Calendar.current
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: start)?.start
            ?? calendar.startOfDay(for: start)
        return Section("This week") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BioSpacing.sm) {
                    ForEach(0 ..< 7, id: \.self) { offset in
                        let day = calendar.date(byAdding: .day, value: offset, to: weekStart) ?? start
                        weekDayButton(day, calendar: calendar)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func weekDayButton(_ day: Date, calendar: Calendar) -> some View {
        let isSelected = calendar.isDate(day, inSameDayAs: start)
        let dotColor = dotAccent(for: day, calendar: calendar)
        return Button {
            selectWeekDay(day, calendar: calendar)
        } label: {
            VStack(spacing: 4) {
                Text(day.formatted(.dateTime.weekday(.narrow)))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isSelected ? BioColor.strength : .secondary)
                Text(day.formatted(.dateTime.day()))
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                Circle()
                    .fill(dotColor ?? .clear)
                    .frame(width: 6, height: 6)
            }
            .frame(minWidth: 46, minHeight: 64)
            .bioCardChrome(
                radius: BioRadius.chip,
                tint: isSelected ? BioColor.strength : nil,
                sunken: !isSelected
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).month().day()))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectWeekDay(_ day: Date, calendar: Calendar) {
        let duration = max(end.timeIntervalSince(start), 3600)
        let timeComponents = calendar.dateComponents([.hour, .minute], from: start)
        let dayStart = calendar.startOfDay(for: day)
        let newStart = calendar.date(
            bySettingHour: timeComponents.hour ?? 9,
            minute: timeComponents.minute ?? 0,
            second: 0,
            of: dayStart
        ) ?? dayStart
        start = newStart
        end = newStart.addingTimeInterval(duration)
    }

    private func dotAccent(for day: Date, calendar: Calendar) -> Color? {
        guard let plan = planner.plans.first(where: {
            calendar.isDate($0.startDate, inSameDayAs: day)
        }) else {
            return nil
        }
        switch plan.activityKind {
        case .gym, .minimumViableSession: return BioColor.strength
        case .walk, .conditioning, .standingBreak: return BioColor.longevity
        case .custom: return BioColor.readiness
        }
    }
}
