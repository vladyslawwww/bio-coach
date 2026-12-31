import BioCoachDomain
import BioCoachPersistence
import SwiftUI

extension FitNotesExerciseSheet {
    var todaySetsCard: some View {
        BioSurfaceCard(tint: BioColor.strength) {
            HStack {
                Text("Today's sets (\(todayEntries.count))")
                    .font(.headline)
                Spacer()
                if !todayEntries.isEmpty {
                    let vol = todayEntries.filter { !$0.loggedSet.isWarmup }
                        .reduce(0.0) { $0 + $1.loggedSet.setVolumeKg }
                    Text("\(vol.formatted(.number.precision(.fractionLength(0)))) kg vol")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            if todayEntries.isEmpty {
                Text("No sets yet. Tap Save Set above.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(todayEntries.enumerated()), id: \.element.id) { index, entry in
                    loggedSetRow(index: index + 1, entry: entry)
                }
            }
        }
    }

    private func loggedSetRow(index: Int, entry: FitNotesLoggedEntry) -> some View {
        HStack(spacing: BioSpacing.sm) {
            Text(entry.loggedSet.isWarmup ? "W" : "#\(index)")
                .font(.caption.bold())
                .foregroundStyle(entry.loggedSet.isWarmup ? .secondary : BioColor.strength)
                .frame(width: 26, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("\(formatKg(entry.loggedSet.loadKg)) kg × \(entry.loggedSet.reps)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                    if !entry.prBadges.isEmpty {
                        Text(entry.prBadges[0].shortLabel)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(BioColor.consistency.opacity(0.22), in: Capsule())
                            .foregroundStyle(BioColor.consistency)
                    }
                }
                if let setNote = entry.loggedSet.note {
                    Text(setNote).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button { beginEdit(entry) } label: {
                Image(systemName: "pencil").font(.caption)
            }
            .buttonStyle(.borderless)
            Button {
                Task {
                    await fitNotes.deleteSet(
                        entry: entry,
                        in: trainingStore,
                        onWorkoutSaved: onWorkoutSaved
                    )
                }
            } label: {
                Image(systemName: "trash").font(.caption).foregroundStyle(BioColor.physique)
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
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
