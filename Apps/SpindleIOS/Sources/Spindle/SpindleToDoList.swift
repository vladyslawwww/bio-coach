import SpindleAnalytics
import SpindleDomain
import SwiftUI

struct SpindleToDoActions {
    let start: @MainActor (EvaluatedRoutineItem) -> Void
    let markDone: @MainActor (EvaluatedRoutineItem) -> Void
    let skip: @MainActor (EvaluatedRoutineItem) -> Void
    let restore: @MainActor (EvaluatedRoutineItem) -> Void
    /// `nil` when there is nothing to undo.
    let undo: (@MainActor () -> Void)?
    let showOnLockScreen: @MainActor (RoutineSlot) -> Void
}

/// What is left today, starting with now. Finished items fold away and can always come back.
struct SpindleToDoList: View {
    let routine: DailyRoutineEvaluation
    let actions: SpindleToDoActions
    let navigator: SpindleNavigator
    @State private var showsFinished = false

    /// The current part of the day first, then the rest in order.
    private var slots: [RoutineSlot] {
        let active = routine.activeSlot
        return [active] + RoutineSlot.allCases.filter { $0 != active }
    }

    private var finished: [EvaluatedRoutineItem] {
        routine.items.filter(\.status.isDoneOrSkipped)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
            ForEach(slots) { slot in
                let due = routine.dueItems(for: slot)
                if !due.isEmpty {
                    section(slot, due: due)
                }
            }
            if !finished.isEmpty {
                finishedItems
            }
            footer
        }
        .foregroundStyle(SpindlePalette.ink)
    }

    private func section(_ slot: RoutineSlot, due: [EvaluatedRoutineItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(slot == routine.activeSlot ? "Left now" : slot.title)
                    .font(SpindleType.display(.title3))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if slot == routine.activeSlot, RoutineLockScreen.isAvailable(for: slot) {
                    Button("Show on Lock Screen") {
                        actions.showOnLockScreen(slot)
                    }
                    .buttonStyle(SpindleTextButtonStyle())
                    .font(.subheadline)
                }
            }
            ForEach(due) { item in
                SpindleToDoRow(item: item, actions: actions)
                if item.id != due.last?.id {
                    Divider().overlay(SpindlePalette.strokeSubtle)
                }
            }
        }
    }

    private var finishedItems: some View {
        DisclosureGroup(isExpanded: $showsFinished) {
            ForEach(finished) { item in
                HStack {
                    Text(item.item.title)
                    Spacer()
                    Text(item.detailText).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                    if item.status == .completedManual || item.status == .skipped {
                        Button("Put back") { actions.restore(item) }
                            .buttonStyle(SpindleTextButtonStyle())
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .frame(minHeight: 44)
            }
        } label: {
            Text("\(finished.count) done or skipped").font(.body.weight(.semibold))
        }
        .tint(SpindlePalette.ink)
    }

    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SpindleSpacing.sm) { footerButtons }
            VStack(alignment: .leading, spacing: SpindleSpacing.xs) { footerButtons }
        }
        .buttonStyle(SpindleSecondaryButtonStyle())
    }

    @ViewBuilder
    private var footerButtons: some View {
        Button("Edit list") { navigator.present(.routine) }
            .accessibilityIdentifier(AccessibilityID.dayEditList)
        Button("Past days") { navigator.open(.pastDays) }
            .accessibilityIdentifier(AccessibilityID.dayPastDays)
        if let undo = actions.undo {
            Button("Undo", action: undo)
        }
    }
}
