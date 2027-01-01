import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// Today's readings in one plain list. Each opens what it is made of.
struct SpindleNumbersView: View {
    let health: HealthStore
    let wellness: WellnessRoutineStore
    let numbers: DailyNumbers
    let navigator: SpindleNavigator

    private struct Reading: Identifiable {
        let id: String
        let title: String
        let value: String
        let detail: String
        /// The goal it counts toward, whose colour its number gets.
        let pillar: PillarKind?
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
        let color = reading.pillar.map { SpindlePillar(kind: $0).color } ?? SpindlePalette.ink
        return Text(isMissing ? "None yet" : reading.value, number: color)
            .font(isMissing ? .body : SpindleType.display(.title2))
            .foregroundStyle(isMissing ? SpindlePalette.inkMuted : SpindlePalette.ink)
    }

    private var measured: [Reading] {
        let history: @MainActor () -> Void = { navigator.present(.analytics(.recovery)) }
        return [
            insight("sleep", .sleep, action: { navigator.open(.strand(.sleep)) }),
            insight("steps", .movement, action: { navigator.open(.strand(.movement)) }),
            insight("hrv", action: history),
            insight("rhr", action: history),
            insight("activeEnergy", action: history),
            insight("body", action: { navigator.present(.body) }),
        ].compactMap(\.self)
    }

    private var intake: [Reading] {
        let stack = wellness.snapshot.supplements
        let taken = wellness.takenSupplementIDs().intersection(Set(stack.map(\.id))).count
        let bottles = wellness.bottlesCompleted().formatted(.number.precision(.fractionLength(0 ... 1)))
        return [
            insight("nutrition", .food, action: { navigator.present(.food) }),
            Reading(
                id: "water",
                title: "Water",
                value: "\(wellness.effectiveWaterMl().formatted()) mL",
                detail: "\(bottles) of \(wellness.snapshot.waterRoutine.dailyBottleGoal) bottles",
                pillar: .food,
                action: { navigator.present(.water) }
            ),
            insight("caffeine", action: { navigator.present(.caffeine) }),
            Reading(
                id: "stack",
                title: "Supplements",
                value: stack.isEmpty ? "None" : "\(taken) of \(stack.count)",
                detail: stack.isEmpty ? "Add what you take" : "Taken today",
                pillar: nil,
                action: { navigator.present(.supplements) }
            ),
        ].compactMap(\.self)
    }

    private func insight(
        _ id: String,
        _ pillar: PillarKind? = nil,
        action: @escaping @MainActor () -> Void
    ) -> Reading? {
        numbers[id].map {
            Reading(
                id: id,
                title: $0.title,
                value: $0.value,
                detail: [$0.context, $0.change].compactMap(\.self).joined(separator: ", "),
                pillar: pillar,
                action: action
            )
        }
    }
}
