import SpindleDomain
import SwiftUI

extension FitNotesTrainView {
    @ViewBuilder
    var statusBanners: some View {
        if trainingStore.state.mode == .offline || trainingStore.state.mode == .error {
            SpindleStatusBanner(
                message: trainingStore.state.mode == .offline
                    ? "You are offline. Workouts still save on this iPhone."
                    : "Past workouts did not load. New ones still save on this iPhone.",
                systemImage: trainingStore.state.mode == .offline ? "wifi.slash" : "exclamationmark.triangle"
            )
            .accessibilityIdentifier(AccessibilityID.trainStatusBanner)
        }
        if fitNotes.restTimer != nil {
            restPill
        }
        if let notice = fitNotes.statusNotice {
            HStack {
                Text(notice).font(.callout)
                Spacer()
                Button("Dismiss", systemImage: "xmark") { fitNotes.statusNotice = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(SpindleTextButtonStyle())
            }
            .foregroundStyle(SpindlePalette.ink)
        }
    }

    private var restPill: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = Int(ceil(fitNotes.restTimer?.remaining(at: context.date) ?? 0))
            HStack(spacing: SpindleSpacing.sm) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(remaining > 0 ? formatTime(remaining) : "Ready")
                        .font(SpindleType.display(.title))
                        .monospacedDigit()
                    Text(remaining > 0 ? "Rest" : "Rest is over").font(.subheadline)
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                Button("-15 s") { fitNotes.adjustRestTimer(by: -15) }.accessibilityLabel("15 seconds less")
                Button("+15 s") { fitNotes.adjustRestTimer(by: 15) }.accessibilityLabel("15 seconds more")
                Button("Skip") { fitNotes.skipRestTimer() }.accessibilityLabel("Skip rest")
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(RestButtonStyle())
            .foregroundStyle(SpindlePalette.ink)
        }
    }

    func exerciseRow(_ group: FitNotesExerciseGroup) -> some View {
        Button {
            activeExercise = FitNotesExerciseSelection(
                name: group.exerciseName,
                exerciseID: group.exerciseID,
                loadKg: group.defaultLoadKg,
                reps: group.defaultReps,
                restSeconds: group.restSeconds
            )
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(group.exerciseName)
                        .font(SpindleType.display(.title3))
                        .foregroundStyle(SpindlePalette.ink)
                    Spacer()
                    Text(rowMeta(group))
                        .font(.subheadline)
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
                if !group.entries.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(group.entries) { entry in
                                setPill(entry)
                            }
                        }
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { substitutionMenu(for: group) }
    }

    private func setPill(_ entry: FitNotesLoggedEntry) -> some View {
        HStack(spacing: 4) {
            if entry.loggedSet.isWarmup {
                Text("W").font(.footnote.bold()).foregroundStyle(SpindlePalette.inkMuted)
            }
            let load = entry.loggedSet.loadKg.formatted(.number.precision(.fractionLength(0 ... 2)))
            Text("\(load) × \(entry.loggedSet.reps)")
                .font(.subheadline)
                .monospacedDigit()
            if !entry.prBadges.isEmpty {
                Text("Best").font(.footnote.bold())
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(SpindlePalette.surfaceSunken, in: Capsule())
    }

    private func rowMeta(_ group: FitNotesExerciseGroup) -> String {
        if group.entries.isEmpty {
            return group.targetSets.map { "0 of \($0) sets" } ?? "Tap to log"
        }
        return "\(group.workingSetCount) set\(group.workingSetCount == 1 ? "" : "s")"
    }

    private func formatTime(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

private struct RestButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .overlay { Capsule().strokeBorder(SpindlePalette.strokeSubtle, lineWidth: 1.5) }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
