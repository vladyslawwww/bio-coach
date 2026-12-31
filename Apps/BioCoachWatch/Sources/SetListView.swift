import BioCoachDomain
import BioCoachSync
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
                    .accessibilityIdentifier("biocoach.watch.set.\(index)")
                    Button(role: .destructive) {
                        Task { await model.deleteSet(id: set.id) }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .frame(width: 40)
                    .accessibilityLabel("Delete set \(index + 1)")
                    .accessibilityIdentifier("biocoach.watch.deleteSet.\(index)")
                }
            }
        }
    }
}

struct SyncStatusRow: View {
    let state: WatchSyncState
    let retry: () -> Void

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case let .pending(count):
            VStack(spacing: 4) {
                Label(
                    "\(count) saved on watch, waiting for iPhone",
                    systemImage: "arrow.triangle.2.circlepath"
                )
                .font(.footnote)
                .accessibilityIdentifier("biocoach.watch.syncPending")
                Button("Retry sync", action: retry)
                    .accessibilityIdentifier("biocoach.watch.retrySync")
            }
        case .synced:
            Label("Synced to iPhone", systemImage: "checkmark.circle")
                .font(.footnote)
                .accessibilityIdentifier("biocoach.watch.syncDone")
        }
    }
}
