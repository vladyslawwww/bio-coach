import SpindleAnalytics
import SwiftUI

/// Today's readings in one plain list. Each opens what it is made of.
struct SpindleNumbersView: View {
    let health: HealthStore
    let wellness: WellnessRoutineStore
    let motivation: DailyMotivationSnapshot
    let navigator: SpindleNavigator

    private struct Reading: Identifiable {
        let id: String
        let title: String
        let value: String
        let detail: String
        let action: @MainActor () -> Void
    }

    var body: some View {
        SpindleList {
            if let banner = health.bannerMessage {
                Text(banner).accessibilityIdentifier(AccessibilityID.numbersStatusBanner)
                if health.isShowingRetryBanner {
                    Button("Try again") { Task { await health.retrySync() } }
                        .accessibilityIdentifier(AccessibilityID.bannerRetry)
                }
            }
            Section("Body and recovery") {
                ForEach(measured) { row($0) }
            }
            Section("Today's intake") {
                ForEach(intake) { row($0) }
            }
        }
        .navigationTitle("Numbers")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Charts") { navigator.present(.analytics(.recovery)) }
                    .accessibilityIdentifier(AccessibilityID.numbersCharts)
            }
        }
        .refreshable { await wellness.refresh() }
    }

    private func row(_ reading: Reading) -> some View {
        Button(action: reading.action) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    names(reading)
                    Spacer(minLength: SpindleSpacing.md)
                    value(reading)
                }
                VStack(alignment: .leading, spacing: 4) {
                    names(reading)
                    value(reading)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(AccessibilityID.numbersReading)
    }

    private func names(_ reading: Reading) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(reading.title).font(.body.weight(.semibold)).foregroundStyle(SpindlePalette.ink)
            Text(reading.detail).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
        }
    }

    private func value(_ reading: Reading) -> some View {
        let isMissing = reading.value == "No data"
        return Text(isMissing ? "None yet" : reading.value)
            .font(isMissing ? .body : SpindleType.display(.title2))
            .foregroundStyle(isMissing ? SpindlePalette.inkMuted : SpindlePalette.ink)
    }

    private var measured: [Reading] {
        let history: @MainActor () -> Void = { navigator.present(.analytics(.recovery)) }
        return [
            insight("sleep", action: { navigator.open(.strand(.readiness)) }),
            insight("steps", action: { navigator.open(.strand(.longevity)) }),
            insight("hrv", action: history),
            insight("rhr", action: history),
            insight("activeEnergy", action: history),
            insight("body", action: { navigator.present(.body) }),
        ].compactMap(\.self)
    }

    private var intake: [Reading] {
        let stack = wellness.snapshot.allSupplements
        let taken = wellness.todayTakenSupplementIDs().intersection(Set(stack.map(\.id))).count
        let bottles = wellness.todayBottlesCompleted().formatted(.number.precision(.fractionLength(0 ... 1)))
        return [
            insight("nutrition", action: { navigator.present(.food) }),
            Reading(
                id: "water",
                title: "Water",
                value: "\(wellness.todayEffectiveWaterMl().formatted()) mL",
                detail: "\(bottles) of \(wellness.todayBottleGoal) bottles",
                action: { navigator.present(.water) }
            ),
            insight("caffeine", action: { navigator.present(.caffeine) }),
            Reading(
                id: "stack",
                title: "Supplements",
                value: stack.isEmpty ? "None" : "\(taken) of \(stack.count)",
                detail: stack.isEmpty ? "Add what you take" : "Taken today",
                action: { navigator.present(.supplements) }
            ),
        ].compactMap(\.self)
    }

    private func insight(
        _ id: String,
        action: @escaping @MainActor () -> Void
    ) -> Reading? {
        motivation.metric(id: id).map {
            Reading(
                id: id,
                title: $0.title,
                value: $0.valueText,
                detail: [$0.subtitle, $0.deltaText].compactMap(\.self).joined(separator: ", "),
                action: action
            )
        }
    }
}
