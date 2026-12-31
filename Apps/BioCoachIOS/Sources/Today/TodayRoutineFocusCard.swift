import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

/// Blunt time-of-day routine card showing only items currently due, with 1-tap actions and zero-shame skip.
struct TodayRoutineFocusCard: View {
    let evaluation: DailyRoutineEvaluation
    @Binding var selectedSlot: RoutineSlot
    let canUndo: Bool
    let onPrimaryAction: (EvaluatedRoutineItem) -> Void
    let onMarkDone: (EvaluatedRoutineItem) -> Void
    let onSkip: (EvaluatedRoutineItem) -> Void
    let onResetItem: (EvaluatedRoutineItem) -> Void
    let onUndo: () -> Void
    let onEditSchedule: () -> Void

    @State var showCompleted = false
    @Environment(\.bioSensorySafe) var sensorySafe
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Side by side at regular sizes, stacked once accessibility sizes would squeeze text into narrow
    /// columns.
    func adaptiveRow(
        alignment: VerticalAlignment = .center,
        spacing: CGFloat? = nil,
        @ViewBuilder content: () -> some View
    ) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        return layout { content() }
    }

    var slotItems: [EvaluatedRoutineItem] {
        evaluation.actionableItems(for: selectedSlot)
    }

    var dueItems: [EvaluatedRoutineItem] {
        slotItems.filter(\.status.isDueNow)
    }

    var finishedItems: [EvaluatedRoutineItem] {
        slotItems.filter(\.status.isDoneOrSkipped)
    }

    var body: some View {
        BioSurfaceCard {
            headerRow
            slotPicker
            liveActivityButton
            if let firstDue = dueItems.first {
                primaryBluntCTA(for: firstDue)
                VStack(spacing: BioSpacing.xs) {
                    ForEach(dueItems) { item in
                        dueRow(item)
                    }
                }
            } else {
                caughtUpCard
            }
            if !finishedItems.isEmpty {
                completedDisclosure
            }
            if canUndo {
                undoRow
            }
        }
    }

    private var headerRow: some View {
        adaptiveRow(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(selectedSlot.title) Routine")
                    .font(.headline)
                Text(subtitleText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: onEditSchedule) {
                Label("Schedule", systemImage: "slider.horizontal.3")
                    .font(.caption.weight(.semibold))
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .accessibilityIdentifier(AccessibilityID.todayRoutineSettingsButton)
        }
    }

    private var slotPicker: some View {
        Picker("Routine window", selection: $selectedSlot) {
            ForEach(RoutineSlot.allCases) { slot in
                Text(slot.title).tag(slot)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier(AccessibilityID.todaySlotPicker)
    }

    private func primaryBluntCTA(for item: EvaluatedRoutineItem) -> some View {
        Button {
            onPrimaryAction(item)
        } label: {
            adaptiveRow(spacing: BioSpacing.sm) {
                Image(systemName: iconName(for: item.item.kind))
                    .font(.title3.weight(.semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Do now: \(item.item.title)")
                        .font(.subheadline.weight(.bold))
                    Text(item.detailText)
                        .font(.caption)
                        .opacity(0.9)
                }
                .multilineTextAlignment(.leading)
                if !typeSize.isAccessibilitySize {
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title3)
                }
            }
            .padding(.horizontal, BioSpacing.md)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: BioRadius.button))
        .tint(BioColor.strength)
        .accessibilityIdentifier(AccessibilityID.todayPrimaryRoutineAction)
    }

    private var caughtUpCard: some View {
        Button(action: onEditSchedule) {
            HStack(spacing: BioSpacing.sm) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title3)
                    .foregroundStyle(BioColor.longevity)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(selectedSlot.title) routine complete")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Nothing left due in this window. Calm focus.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(BioSpacing.sm)
            .bioCardChrome(radius: BioRadius.chip, sunken: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.todayPrimaryRoutineAction)
    }
}
