import SpindleDomain
import SpindleSync
import SwiftUI

struct WatchTrainingPage: View {
    let model: WatchLoggerModel
    let start: (_ isShort: Bool) -> Void
    let resume: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Training").font(SpindleType.display(.title2))
            SyncStatusRow(state: model.syncState)
            Spacer(minLength: 0)
            if model.draft == nil {
                if model.lastFinishedSessionID != nil {
                    Button("Undo finish") { Task { await model.undoFinish() } }
                        .accessibilityIdentifier("spindle.watch.undoFinish")
                } else {
                    Button("Short session") { start(true) }
                        .accessibilityIdentifier("spindle.watch.startMinimumViableSession")
                }
                Button("Start training") { start(false) }
                    .buttonStyle(WatchPrimaryButtonStyle())
                    .accessibilityIdentifier("spindle.watch.startSession")
            } else {
                Button("Back to training", action: resume).buttonStyle(WatchPrimaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Logs sets. While resting, the countdown comes first.
struct WatchTrainingView: View {
    let model: WatchLoggerModel
    @State private var asksToDiscard = false

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if let timer = model.rest.timer {
                    WatchRestView(rest: model.rest, timer: timer)
                }
                if let message = model.errorMessage {
                    Text(message).font(.footnote).accessibilityIdentifier("spindle.watch.error")
                }
                SetFormView(model: model)
                if let draft = model.draft {
                    SetListView(sets: draft.sets, editingID: model.editingSetID, model: model)
                    finishButtons(draft)
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle(title)
        .containerBackground(SpindleColor.ground, for: .navigation)
    }

    private var title: String {
        let count = model.draft?.sets.count ?? 0
        return count == 0 ? "Training" : count == 1 ? "1 set" : "\(count) sets"
    }

    private func discardTitle(_ count: Int) -> String {
        count == 1 ? "Discard 1 set? This cannot be undone." : "Discard \(count) sets? This cannot be undone."
    }

    @ViewBuilder
    private func finishButtons(_ draft: WatchSessionDraft) -> some View {
        Button("Finish training") { Task { await model.finishSession() } }
            .disabled(draft.sets.isEmpty)
            .accessibilityIdentifier("spindle.watch.finishSession")
        Button("Discard", role: .destructive) {
            if draft.sets.isEmpty {
                Task { await model.discardDraft() }
            } else {
                asksToDiscard = true
            }
        }
        .tint(.red)
        .accessibilityIdentifier("spindle.watch.discardDraft")
        .confirmationDialog(discardTitle(draft.sets.count), isPresented: $asksToDiscard) {
            Button("Discard", role: .destructive) { Task { await model.discardDraft() } }
        }
    }
}
