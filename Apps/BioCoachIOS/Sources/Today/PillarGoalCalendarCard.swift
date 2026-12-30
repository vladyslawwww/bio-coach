import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

enum PillarCalendarDisplayMode: String, CaseIterable, Identifiable {
    case month
    case week

    var id: String {
        rawValue
    }

    var title: String {
        self == .month ? "Month" : "Week"
    }
}

/// Flo-inspired interactive Month/Week 5-Pillar Goal Calendar with completion rings,
/// milestone hearts, single-pillar lens filtering, and day-level goal vs actual breakdown.
struct PillarGoalCalendarCard: View {
    let input: HistoricalAnalytics3DEngine.Input
    let thresholds: PillarGoalThresholds
    let calendar: Calendar
    let referenceDate: Date
    var isPrimarySurface = true

    @State var displayMode: PillarCalendarDisplayMode = .month
    @State var focusedPillar: PillarKind?
    @State var displayedMonthOffset = 0
    @State var selectedDayID: String?
    @Environment(\.bioSensorySafe) var sensorySafe
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var displayedMonthDate: Date {
        calendar.date(byAdding: .month, value: displayedMonthOffset, to: referenceDate) ?? referenceDate
    }

    var monthData: PillarCalendarMonth {
        PillarCalendarEngine.month(containing: displayedMonthDate, input: input, thresholds: thresholds)
    }

    var visibleDays: [PillarCalendarDay] {
        switch displayMode {
        case .month:
            return monthData.days
        case .week:
            let todayStart = calendar.startOfDay(for: referenceDate)
            let start = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
            return PillarCalendarEngine.range(
                from: start,
                to: todayStart,
                input: input,
                thresholds: thresholds
            )
        }
    }

    var selectedDay: PillarCalendarDay? {
        let days = visibleDays
        if let selectedDayID, let match = days.first(where: { $0.id == selectedDayID }) {
            return match
        }
        return days.first(where: \.isToday) ?? days.last
    }

    var body: some View {
        BioSurfaceCard {
            headerRow
            pillarFilterStrip
            if displayMode == .month {
                monthNavigationRow
                monthGrid
            } else {
                weekStrip
            }
            calendarLegendFooter
            if let selectedDay {
                selectedDayBreakdown(selectedDay)
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Pillar Goal Calendar").font(.headline)
                Text(headerSubtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            modeToggleButton
        }
    }

    @ViewBuilder
    private var modeToggleButton: some View {
        let btn = Button {
            withAnimation(BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)) {
                displayMode = displayMode == .month ? .week : .month
            }
        } label: {
            Text(displayMode == .month ? "Week" : "Month").font(.caption.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)

        if isPrimarySurface {
            btn.accessibilityIdentifier(AccessibilityID.todayCalendarModeToggle)
        } else {
            btn
        }
    }

    private var headerSubtitle: String {
        if let focusedPillar {
            let hits = monthData.pillarMetCounts[focusedPillar, default: 0]
            return "\(focusedPillar.title): \(hits) met day\(hits == 1 ? "" : "s") this month"
        }
        let activeDays = monthData.days.count { !$0.isFuture && ($0.metCount > 0 || $0.partialCount > 0) }
        return "\(monthData.fullSweepDays) full heart days · \(activeDays) active days"
    }

    private var pillarFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterPill(title: "All 5", icon: "heart.fill", tint: BioColor.longevity, pillar: nil)
                ForEach(PillarKind.allCases) { pillar in
                    let bio = BioPillar(kind: pillar)
                    filterPill(title: pillar.title, icon: bio.systemImage, tint: bio.color, pillar: pillar)
                }
            }
        }
    }

    private func filterPill(title: String, icon: String, tint: Color, pillar: PillarKind?) -> some View {
        let selected = focusedPillar == pillar
        return Button {
            withAnimation(BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)) {
                focusedPillar = pillar
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(selected ? tint : .secondary)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(selected ? tint.opacity(0.18) : BioColor.surfaceSunken, in: Capsule())
            .overlay {
                if selected {
                    Capsule().strokeBorder(tint.opacity(0.65), lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
