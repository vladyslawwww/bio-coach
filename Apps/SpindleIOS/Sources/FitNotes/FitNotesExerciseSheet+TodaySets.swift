import SpindleDomain
import SpindlePersistence
import SwiftUI

extension FitNotesExerciseSheet {
    var todaySetsCard: some View {
        SpindleSurfaceCard {
            HStack {
                Text("Logged today")
                    .font(SpindleType.display(.title3))
                Spacer()
                if !todayEntries.isEmpty {
                    let vol = todayEntries.filter { !$0.loggedSet.isWarmup }
                        .reduce(0.0) { $0 + $1.loggedSet.setVolumeKg }
                    Text("\(vol.formatted(.number.precision(.fractionLength(0)))) kg lifted")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
            }
            if todayEntries.isEmpty {
                Text("No sets yet.")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            } else {
                ForEach(Array(todayEntries.enumerated()), id: \.element.id) { index, entry in
                    loggedSetRow(index: index + 1, entry: entry)
                }
            }
        }
    }

    private func loggedSetRow(index: Int, entry: FitNotesLoggedEntry) -> some View {
        HStack(spacing: SpindleSpacing.sm) {
            Text(entry.loggedSet.isWarmup ? "W" : "\(index)")
                .font(.footnote.bold())
                .foregroundStyle(SpindlePalette.inkMuted)
                .frame(width: 26, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("\(formatKg(entry.loggedSet.loadKg)) kg × \(entry.loggedSet.reps)")
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                    if !entry.prBadges.isEmpty {
                        Text(entry.prBadges[0].shortLabel)
                            .font(.footnote.bold())
                    }
                }
                if let setNote = entry.loggedSet.note {
                    Text(setNote).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                }
            }
            Spacer()
            Button { beginEdit(entry) } label: {
                Image(systemName: "pencil").frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Edit set \(index)")
            Button {
                Task {
                    await fitNotes.deleteSet(
                        entry: entry,
                        in: trainingStore,
                        onWorkoutSaved: onWorkoutSaved
                    )
                }
            } label: {
                Image(systemName: "trash").frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete set \(index)")
        }
    }

    private func beginEdit(_ entry: FitNotesLoggedEntry) {
        editingEntry = entry
        seedEquipment(from: entry.loggedSet)
        loadKg = entry.loggedSet.loadKg
        reps = entry.loggedSet.reps
        rir = entry.loggedSet.rir
        isWarmup = entry.loggedSet.isWarmup
        note = entry.loggedSet.note ?? ""
    }

    func saveOrUpdateSet() async {
        voiceNotice = nil
        let input = DirectSetInput(
            exerciseName: exerciseName,
            exerciseID: exerciseID,
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            isWarmup: isWarmup,
            note: note,
            machineID: machineID,
            venueID: gymID,
            trainingDetails: currentTrainingDetails
        )
        if let editing = editingEntry {
            await fitNotes.updateSet(
                entry: editing,
                input: input,
                in: trainingStore,
                onWorkoutSaved: onWorkoutSaved
            )
            editingEntry = nil
        } else {
            await fitNotes.logSet(
                input,
                restSeconds: restSeconds,
                into: trainingStore,
                onWorkoutSaved: onWorkoutSaved
            )
        }
        note = ""
        saveTick += 1
    }
}
