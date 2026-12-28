import BioCoachDomain
import SwiftUI

extension FitNotesTrainView {
    @ViewBuilder
    var statusBanners: some View {
        if trainingStore.state.mode == .offline || trainingStore.state.mode == .error {
            BioStatusBanner(
                message: trainingStore.state.mode == .offline
                    ? "Offline mode. Workouts stay saved on device."
                    : "History sync paused. Workouts stay saved on device.",
                systemImage: trainingStore.state.mode == .offline ? "wifi.slash" : "exclamationmark.triangle",
                accent: trainingStore.state.mode == .offline ? BioColor.longevity : BioColor.physique
            )
            .accessibilityIdentifier(AccessibilityID.trainStatusBanner)
        }
        if fitNotes.restTimer != nil {
            restPill
        }
        if let notice = fitNotes.statusNotice {
            Button { fitNotes.statusNotice = nil } label: {
                HStack(spacing: 8) {
                    Image(systemName: "trophy.fill").foregroundStyle(BioColor.consistency)
                    Text(notice).font(.caption.weight(.semibold)).foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "xmark").font(.caption2).foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(BioColor.surfaceCard, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var restPill: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = Int(ceil(fitNotes.restTimer?.remaining(at: context.date) ?? 0))
            HStack(spacing: BioSpacing.sm) {
                Image(systemName: "timer").foregroundStyle(BioColor.longevity)
                Text(remaining > 0 ? formatTime(remaining) : "Done")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                Spacer()
                Button("-15s") { fitNotes.adjustRestTimer(by: -15) }.font(.caption.bold())
                Button("+15s") { fitNotes.adjustRestTimer(by: 15) }.font(.caption.bold())
                Button { fitNotes.skipRestTimer() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(BioColor.surfaceCard, in: Capsule())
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
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(rowMeta(group))
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
    }

    private func setPill(_ entry: FitNotesLoggedEntry) -> some View {
        HStack(spacing: 4) {
            if entry.loggedSet.isWarmup {
                Text("W").font(.caption2.bold()).foregroundStyle(.secondary)
            }
            let load = entry.loggedSet.loadKg.formatted(.number.precision(.fractionLength(0 ... 2)))
            Text("\(load) × \(entry.loggedSet.reps)")
                .font(.system(.caption, design: .rounded, weight: .semibold))
                .monospacedDigit()
            if !entry.prBadges.isEmpty {
                Text("PR")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(BioColor.consistency)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(BioColor.surfaceSunken, in: Capsule())
    }

    var datePickerSheet: some View {
        NavigationStack {
            VStack {
                DatePicker("Date", selection: $fitNotes.selectedDate, displayedComponents: [.date])
                    .datePickerStyle(.graphical)
                    .padding()
                Spacer()
            }
            .navigationTitle("Select Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if !fitNotes.isSelectedToday {
                        Button("Today") {
                            fitNotes.jumpToToday()
                            showDatePicker = false
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showDatePicker = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    var dateHeading: String {
        if Calendar.current.isDateInToday(fitNotes.selectedDate) {
            return "Today, \(fitNotes.selectedDate.formatted(.dateTime.month(.abbreviated).day()))"
        }
        if Calendar.current.isDateInYesterday(fitNotes.selectedDate) {
            return "Yesterday, \(fitNotes.selectedDate.formatted(.dateTime.month(.abbreviated).day()))"
        }
        return fitNotes.selectedDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func rowMeta(_ group: FitNotesExerciseGroup) -> String {
        if group.entries.isEmpty {
            return group.targetSets.map { "0/\($0) sets" } ?? "Tap to log"
        }
        return "\(group.workingSetCount) set\(group.workingSetCount == 1 ? "" : "s")"
    }

    private func formatTime(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
