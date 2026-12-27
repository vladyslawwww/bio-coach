import BioCoachDomain
import SwiftUI

extension CalendarPlanView {
    var planHeaderSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                Text("WEEKLY SCHEDULE")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                Text("Plan")
                    .font(.largeTitle.bold())
                    .accessibilityIdentifier(AccessibilityID.calendarTitle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 0, trailing: 4))
            .listRowBackground(Color.clear)
        }
    }

    var weekRail: some View {
        let calendar = Calendar.current
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: start)?.start
            ?? calendar.startOfDay(for: start)
        return Section {
            VStack(alignment: .leading, spacing: BioSpacing.sm) {
                Text("THIS WEEK")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(0 ..< 7, id: \.self) { offset in
                        let day = calendar.date(byAdding: .day, value: offset, to: weekStart) ?? start
                        weekDayButton(day, calendar: calendar)
                    }
                }
            }
            .padding(BioSpacing.md)
            .bioCardChrome(radius: BioRadius.card)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    private func weekDayButton(_ day: Date, calendar: Calendar) -> some View {
        let isSelected = calendar.isDate(day, inSameDayAs: start)
        let dotColor = dotAccent(for: day, calendar: calendar)
        let selectedForeground: Color = colorScheme == .dark ? BioColor.canvasPrimary : .white
        return Button {
            selectWeekDay(day, calendar: calendar)
        } label: {
            VStack(spacing: 4) {
                Text(day.formatted(.dateTime.weekday(.narrow)))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isSelected ? selectedForeground.opacity(0.85) : .secondary)
                Text(day.formatted(.dateTime.day()))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? selectedForeground : .primary)
                Circle()
                    .fill(dotColor.map { isSelected ? selectedForeground : $0 } ?? .clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(
                Capsule().fill(isSelected ? BioColor.strength : BioColor.surfaceSunken)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).month().day()))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectWeekDay(_ day: Date, calendar: Calendar) {
        let duration = max(end.timeIntervalSince(start), 60)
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
