import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// One upcoming milestone: title, remaining work with unit, bead progress bar, and pace-based date range.
struct MilestoneRow: View {
    let item: ProgressMilestones.Item
    let now: Date
    let calendar: Calendar

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spindleSensorySafe) private var sensorySafe

    private var dye: Color {
        SpindlePillar(kind: item.pillar).color
    }

    var body: some View {
        let headerLayout = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))

        VStack(alignment: .leading, spacing: 8) {
            headerLayout {
                Text(item.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(SpindlePalette.ink)
                if typeSize < .xxLarge {
                    Spacer(minLength: SpindleSpacing.sm)
                }
                Text(item.remainingText, number: dye)
                    .font(.subheadline)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            beadBar
            caption
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title)
        .accessibilityValue(spokenValue)
        .accessibilityIdentifier(AccessibilityID.milestonesItem)
    }

    private var beadBar: some View {
        GeometryReader { proxy in
            let width = max(0, proxy.size.width)
            let beadSize: CGFloat = 14
            let trackWidth = max(0, width - beadSize / 2)
            let fillWidth = max(item.progress > 0 ? 6 : 0, trackWidth * item.progress)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(dye.opacity(0.45))
                    .frame(width: trackWidth, height: 2)
                Capsule()
                    .fill(dye)
                    .frame(width: fillWidth, height: 8)
                    .animation(
                        reduceMotion || sensorySafe ? nil : .easeOut(duration: 0.45),
                        value: item.progress
                    )
                Circle()
                    .fill(SpindlePalette.canvasPrimary)
                    .overlay {
                        Circle().strokeBorder(dye, lineWidth: 2.5)
                    }
                    .frame(width: beadSize, height: beadSize)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }

    private var caption: some View {
        let captionLayout = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))

        return captionLayout {
            Text(dateText)
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
            if typeSize < .xxLarge {
                Spacer(minLength: SpindleSpacing.sm)
            }
            Text(item.doneText)
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
        }
    }

    private var dateText: String {
        guard let dates = item.expectedDates else { return "No date yet" }
        return "\(Self.formatDay(dates.lowerBound, now: now, calendar: calendar)) to "
            + Self.formatDay(dates.upperBound, now: now, calendar: calendar)
    }

    private var spokenValue: String {
        let percent = Int((item.progress * 100).rounded())
        return "\(item.doneText), \(item.remainingText), \(percent) percent. \(dateText)"
    }

    static func formatDay(_ date: Date, now: Date, calendar: Calendar) -> String {
        date.formatted(
            Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
                .day()
                .month(.wide)
                .year(calendar.isDate(date, equalTo: now, toGranularity: .year) ? .omitted : .defaultDigits)
        )
    }
}
