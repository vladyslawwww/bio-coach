import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension PillarGoalCalendarCard {
    var monthNavigationRow: some View {
        HStack {
            prevMonthButton
            Spacer()
            Text(monthTitle(displayedMonthDate)).font(.subheadline.weight(.semibold))
            if displayedMonthOffset != 0 {
                Button("Today") {
                    displayedMonthOffset = 0
                    selectedDayID = nil
                }
                .font(.caption2.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            Spacer()
            nextMonthButton
        }
    }

    @ViewBuilder
    private var prevMonthButton: some View {
        let btn = Button {
            displayedMonthOffset -= 1
            selectedDayID = nil
        } label: {
            Image(systemName: "chevron.left").frame(width: 28, height: 28)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .accessibilityLabel("Previous month")

        if isPrimarySurface {
            btn.accessibilityIdentifier(AccessibilityID.todayCalendarPrevMonth)
        } else {
            btn
        }
    }

    @ViewBuilder
    private var nextMonthButton: some View {
        let btn = Button {
            displayedMonthOffset += 1
            selectedDayID = nil
        } label: {
            Image(systemName: "chevron.right").frame(width: 28, height: 28)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .accessibilityLabel("Next month")

        if isPrimarySurface {
            btn.accessibilityIdentifier(AccessibilityID.todayCalendarNextMonth)
        } else {
            btn
        }
    }

    var weekStrip: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
            ForEach(visibleDays) { day in
                dayCell(day, showWeekday: true)
            }
        }
    }

    var monthGrid: some View {
        let leadingSlots = leadingEmptyWeekdayCount(for: monthData.monthStart)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        return VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(weekdaySymbols, id: \.self) { label in
                    Text(label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(0 ..< leadingSlots, id: \.self) { _ in Color.clear.frame(height: 48) }
                ForEach(monthData.days) { day in dayCell(day, showWeekday: false) }
            }
        }
    }

    var calendarLegendFooter: some View {
        HStack(spacing: BioSpacing.md) {
            Label("Full day", systemImage: "heart.fill").foregroundStyle(BioColor.longevity)
            Label("Protected", systemImage: "shield.fill").foregroundStyle(BioColor.consistency)
            Label("Partial", systemImage: "circle.lefthalf.filled").foregroundStyle(.secondary)
            Spacer()
        }
        .font(.caption2)
        .padding(.top, 2)
    }

    private var weekdaySymbols: [String] {
        let raw = calendar.veryShortWeekdaySymbols
        let offset = max(0, calendar.firstWeekday - 1)
        return Array(raw[offset...]) + Array(raw[..<offset])
    }

    private func leadingEmptyWeekdayCount(for monthStart: Date) -> Int {
        let weekday = calendar.component(.weekday, from: monthStart)
        return (weekday - calendar.firstWeekday + 7) % 7
    }

    func shortWeekday(_ date: Date) -> String {
        let idx = max(0, min(6, calendar.component(.weekday, from: date) - 1))
        return calendar.shortWeekdaySymbols[idx]
    }

    func monthTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: date)
    }

    func formattedDayHeader(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}
