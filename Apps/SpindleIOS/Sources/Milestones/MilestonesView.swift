import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// The next milestone, its pace-based date range, every active milestone, and earned milestones that stay.
struct MilestonesView: View {
    let milestones: ProgressMilestones
    let now: Date
    let calendar: Calendar
    let isInFront: Bool
    let onAskClew: (String) -> Void

    @Environment(\.spindleSky) private var sky
    private static let skyAbove: CGFloat = 400

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                hero
                if !milestones.items.isEmpty {
                    activeList
                }
                if !reachedSummaries.isEmpty {
                    reachedSection
                }
                Button("Ask Clew about your pace") {
                    onAskClew("How are my milestones looking at my current pace?")
                }
                .buttonStyle(SpindleSecondaryButtonStyle())
                .accessibilityIdentifier(AccessibilityID.milestonesAsk)
            }
            .foregroundStyle(SpindlePalette.ink)
            .padding(.horizontal, SpindleSpacing.lg)
            .padding(.vertical, SpindleSpacing.md)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .spindleCanvasBackground()
        .navigationTitle("Milestones")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            if let next = milestones.next {
                Text("Next: \(next.title).")
                    .font(SpindleType.display(.largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.milestonesHeadline)
                heroSubtitle(for: next)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !milestones.earned.isEmpty {
                Text("Everything you aimed for is reached.")
                    .font(SpindleType.display(.largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.milestonesHeadline)
                Text("Set a new goal or log your next session to start the next milestone.")
                    .foregroundStyle(SpindlePalette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("No milestones yet.")
                    .font(SpindleType.display(.largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.milestonesHeadline)
                Text("Log a workout, a weigh-in, or some steps, and your next milestone shows up here.")
                    .foregroundStyle(SpindlePalette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SpindleStage(
                action: stageAction(for: milestones.next),
                skyAbove: Self.skyAbove,
                isInFront: isInFront
            )
        }
    }

    @ViewBuilder
    private func heroSubtitle(for item: ProgressMilestones.Item) -> some View {
        if let dates = item.expectedDates {
            let accent = sky?.textDye(item.pillar.order).color ?? SpindlePillar(kind: item.pillar).color
            Text("""
            If you keep this pace, between \
            \(Text(day(dates.lowerBound)).foregroundStyle(accent).fontWeight(.semibold)) and \
            \(Text(day(dates.upperBound)).foregroundStyle(accent).fontWeight(.semibold)).
            """)
        } else {
            Text("No date yet. A range shows up once your recent pace settles.")
                .foregroundStyle(SpindlePalette.inkMuted)
        }
    }

    private var activeList: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.md) {
            ForEach(milestones.items) { item in
                MilestoneRow(item: item, now: now, calendar: calendar)
                if item.id != milestones.items.last?.id {
                    Divider().overlay(SpindlePalette.strokeSubtle)
                }
            }
        }
    }

    private var reachedSection: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text("Reached")
                .font(SpindleType.display(.title3))
                .accessibilityAddTraits(.isHeader)
            Text("Earned milestones stay, even after a break.")
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
            ForEach(reachedSummaries) { entry in
                HStack(alignment: .firstTextBaseline, spacing: SpindleSpacing.sm) {
                    Circle()
                        .fill(SpindlePillar(kind: entry.pillar).color)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title).font(.body.weight(.semibold))
                        if let earlier = entry.earlier {
                            Text(earlier)
                                .font(.footnote)
                                .foregroundStyle(SpindlePalette.inkMuted)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(AccessibilityID.milestonesReached)
            }
        }
        .padding(.top, SpindleSpacing.xs)
    }

    private struct ReachedSummary: Identifiable {
        let id: String
        let pillar: PillarKind
        let title: String
        let earlier: String?
    }

    private var reachedSummaries: [ReachedSummary] {
        var order: [String] = []
        var grouped: [String: [ProgressMilestones.Earned]] = [:]
        for item in milestones.earned {
            let groupKey = item.kind == .lift
                ? item.id.split(separator: "-").dropLast().joined(separator: "-")
                : item.kind.rawValue
            if grouped[groupKey] == nil {
                order.append(groupKey)
            }
            grouped[groupKey, default: []].append(item)
        }
        return order.compactMap { key -> ReachedSummary? in
            guard let group = grouped[key], let top = group.first else { return nil }
            let others = Array(group.dropFirst())
            let earlier: String?
            if others.isEmpty {
                earlier = nil
            } else {
                let shown = others.prefix(3).map { shortEarnedLabel($0) }
                let extra = others.count - shown.count
                let suffix = extra > 0 ? ", and \(extra) more" : ""
                earlier = "Earlier: \(shown.joined(separator: ", "))\(suffix)"
            }
            return ReachedSummary(id: top.id, pillar: top.pillar, title: top.title, earlier: earlier)
        }
    }

    private func shortEarnedLabel(_ earned: ProgressMilestones.Earned) -> String {
        let number = ((earned.value * 100).rounded() / 100)
            .formatted(.number.precision(.fractionLength(0 ... 2)))
        switch earned.unit {
        case .workouts: return number
        case .steps: return Int(earned.value.rounded()).formatted()
        case .kilograms, .centimeters, .kilometers: return "\(number) \(earned.unit.symbol)"
        }
    }

    private func stageAction(for item: ProgressMilestones.Item?) -> NextAction {
        switch item?.kind {
        case .workouts, .lift: .train
        case .bodyGoal: .weighIn
        case .steps, .distanceOnFoot, nil: .walk
        }
    }

    private func day(_ date: Date) -> String {
        MilestoneRow.formatDay(date, now: now, calendar: calendar)
    }
}
