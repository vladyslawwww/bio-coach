import SpindleDomain
import SpindleSync
import SwiftUI

struct SetListView: View {
    let sets: [ExerciseSetLog]
    let editingID: UUID?
    let model: WatchLoggerModel

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(sets.enumerated()), id: \.element.id) { index, set in
                HStack {
                    Button {
                        model.beginEditing(set)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("\(index + 1). \(set.exerciseName)").font(.footnote.bold())
                            Text(
                                "\(formatLoad(set.loadKg)) kg × \(set.reps), \(set.rir) in reserve"
                            )
                            .font(.footnote)
                        }
                    }
                    .tint(set.id == editingID ? SpindleColor.ink : SpindleColor.inkMuted)
                    .accessibilityIdentifier("spindle.watch.set.\(index)")
                    Button(role: .destructive) {
                        Task { await model.deleteSet(id: set.id) }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .frame(width: 40)
                    .accessibilityLabel("Delete set \(index + 1)")
                    .accessibilityIdentifier("spindle.watch.deleteSet.\(index)")
                }
            }
        }
    }
}

struct SyncStatusRow: View {
    let state: WatchSyncState

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case let .pending(count):
            Text(count == 1 ? "1 workout waits for your iPhone" : "\(count) workouts wait for your iPhone")
                .font(.footnote)
                .foregroundStyle(SpindleColor.inkMuted)
                .accessibilityIdentifier("spindle.watch.syncPending")
        case .synced:
            Text("Saved on your iPhone")
                .font(.footnote)
                .foregroundStyle(SpindleColor.inkMuted)
                .accessibilityIdentifier("spindle.watch.syncDone")
        }
    }
}
