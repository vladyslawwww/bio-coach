import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension TodayRoutineFocusCard {
    func dueRow(_ evaluated: EvaluatedRoutineItem) -> some View {
        adaptiveRow(spacing: BioSpacing.sm) {
            Button {
                onPrimaryAction(evaluated)
            } label: {
                HStack(spacing: BioSpacing.sm) {
                    Image(systemName: iconName(for: evaluated.item.kind))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(accentColor(for: evaluated.item.kind))
                        .frame(minWidth: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(evaluated.item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(evaluated.detailText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: BioSpacing.sm) {
                dueRowTrailingButtons(evaluated)
            }
        }
        .padding(.horizontal, BioSpacing.sm)
        .padding(.vertical, 8)
        .bioCardChrome(radius: BioRadius.chip, sunken: true)
    }

    @ViewBuilder
    private func dueRowTrailingButtons(_ evaluated: EvaluatedRoutineItem) -> some View {
        Button {
            onMarkDone(evaluated)
        } label: {
            Image(systemName: "checkmark.circle")
                .font(.title3)
                .foregroundStyle(BioColor.longevity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mark \(evaluated.item.title) done")

        Button {
            onSkip(evaluated)
        } label: {
            Text("Skip")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(BioColor.surfaceSunken, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Skip \(evaluated.item.title) today")
    }

    var completedDisclosure: some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            Button {
                withAnimation(BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)) {
                    showCompleted.toggle()
                }
            } label: {
                HStack {
                    Text("\(finishedItems.count) done or skipped")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: showCompleted ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if showCompleted {
                ForEach(finishedItems) { item in
                    finishedRow(item)
                }
            }
        }
        .padding(.top, 2)
    }

    private func finishedRow(_ evaluated: EvaluatedRoutineItem) -> some View {
        let skipped = evaluated.status == .skipped
        return HStack(spacing: BioSpacing.sm) {
            Image(systemName: skipped ? "forward.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(skipped ? Color.secondary : BioColor.longevity)
            VStack(alignment: .leading, spacing: 1) {
                Text(evaluated.item.title).font(.caption.weight(.semibold))
                Text(evaluated.detailText).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            if evaluated.status == .completedManual || skipped {
                Button("Undo") { onResetItem(evaluated) }
                    .font(.caption2.weight(.semibold))
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
        }
        .padding(.vertical, 4)
    }

    var undoRow: some View {
        HStack {
            Text("Routine updated").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Undo", action: onUndo)
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.mini)
        }
    }

    var subtitleText: String {
        let done = finishedItems.count
        let total = slotItems.count
        guard total > 0 else { return "No items enabled for \(selectedSlot.title.lowercased())" }
        return dueItems.isEmpty
            ? "\(done) of \(total) handled"
            : "\(dueItems.count) due now · \(done) of \(total) handled"
    }

    func iconName(for kind: RoutineItemKind) -> String {
        switch kind {
        case .weighIn: "scalemass.fill"
        case .bodyMeasurements: "ruler.fill"
        case .moodEnergyCheckIn: "face.smiling.inverse"
        case .morningSupplements, .eveningSupplements: "pills.fill"
        case .caffeineLog: "cup.and.saucer.fill"
        case .hydrationTarget: "drop.fill"
        case .workoutOrMVS: "dumbbell.fill"
        case .eveningCloseout: "moon.stars.fill"
        }
    }

    func accentColor(for kind: RoutineItemKind) -> Color {
        switch kind {
        case .weighIn, .bodyMeasurements: BioColor.physique
        case .moodEnergyCheckIn, .caffeineLog: BioColor.readiness
        case .morningSupplements, .eveningSupplements, .hydrationTarget: BioColor.longevity
        case .workoutOrMVS: BioColor.strength
        case .eveningCloseout: BioColor.consistency
        }
    }
}
