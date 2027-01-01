import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// A month of days, each drawn as its own small spindle. Finished days stay wound.
struct SpindlePastDaysView: View {
    let input: HistoricalAnalytics3DEngine.Input
    let thresholds: PillarGoalThresholds
    @State private var monthOffset = 0
    @State private var selectedID: String?

    private var calendar: Calendar {
        input.calendar
    }

    private var monthDate: Date {
        calendar.date(byAdding: .month, value: monthOffset, to: input.referenceDate) ?? input.referenceDate
    }

    var body: some View {
        let month = PillarCalendarEngine.month(containing: monthDate, input: input, thresholds: thresholds)
        let selected = month.days.first { $0.id == selectedID } ?? month.days.first(where: \.isToday)
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                monthBar
                grid(month, selected: selected)
                if let selected {
                    detail(selected)
                }
            }
            .foregroundStyle(SpindlePalette.ink)
            .padding(SpindleSpacing.lg)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .spindleCanvasBackground()
        .navigationTitle("Past days")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var monthBar: some View {
        HStack {
            Text(monthDate.formatted(.dateTime.month(.wide).year()))
                .font(SpindleType.display(.title2))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { monthOffset -= 1 } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous month")
            .accessibilityIdentifier(AccessibilityID.pastDaysPreviousMonth)
            Button { monthOffset += 1 } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .disabled(monthOffset >= 0)
            .accessibilityLabel("Next month")
            .accessibilityIdentifier(AccessibilityID.pastDaysNextMonth)
        }
        .font(.body.weight(.semibold))
        .onChange(of: monthOffset) { _, _ in selectedID = nil }
    }

    private func grid(_ month: PillarCalendarMonth, selected: PillarCalendarDay?) -> some View {
        let weekday = calendar.component(.weekday, from: month.monthStart)
        let blanks = (weekday - calendar.firstWeekday + 7) % 7
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
            ForEach(0 ..< 7, id: \.self) { index in
                Text(symbols[(first + index) % 7])
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
                    .accessibilityHidden(true)
            }
            ForEach(0 ..< blanks, id: \.self) { _ in Color.clear }
            ForEach(month.days) { cell($0, isSelected: $0.id == selected?.id) }
        }
        // Seven columns cannot fit the largest sizes. The day's detail below scales in full.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func cell(_ day: PillarCalendarDay, isSelected: Bool) -> some View {
        let number = calendar.component(.day, from: day.date)
        return Button { selectedID = day.id } label: {
            VStack(spacing: 2) {
                if day.isFuture {
                    Color.clear.frame(height: 44)
                } else {
                    SpindleMark(progress: progress(of: day)).frame(height: 44)
                }
                Text("\(number)")
                    .font(.footnote.weight(day.isToday ? .bold : .regular).monospacedDigit())
                    .foregroundStyle(day.isFuture ? SpindlePalette.strokeSubtle : SpindlePalette.ink)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .overlay {
                if isSelected {
                    ContainerRelativeShape().strokeBorder(SpindlePalette.ink, lineWidth: 2)
                        .containerShape(.rect(cornerRadius: SpindleRadius.chip))
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(day.isFuture)
        .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue("\(day.metCount + day.protectedCount) of 5 goals met")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func progress(of day: PillarCalendarDay) -> [Double?] {
        day.pillars.map { $0.status.isMetOrProtected ? 1 : ($0.progress > 0 ? min(0.95, $0.progress) : nil) }
    }

    private func detail(_ day: PillarCalendarDay) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(day.isToday ? "Today" : day.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(SpindleType.display(.title3))
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, SpindleSpacing.xs)
            ForEach(day.pillars) { pillar in
                HStack(alignment: .firstTextBaseline, spacing: SpindleSpacing.sm) {
                    Capsule()
                        .fill(SpindlePillar(kind: pillar.pillar).color)
                        .opacity(pillar.status == .open ? 0.4 : 1)
                        .frame(width: 22, height: pillar.status == .open ? 2 : 10)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pillar.pillar.title).font(.body.weight(.semibold))
                        Text(pillar.actualSummary).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                    }
                }
                .padding(.vertical, SpindleSpacing.sm)
                .accessibilityElement(children: .combine)
                .accessibilityValue(pillar.status == .protected ? "Rest day" : pillar.status.label)
            }
        }
    }
}
