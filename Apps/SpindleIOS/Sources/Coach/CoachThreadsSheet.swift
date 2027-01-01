import SpindleDomain
import SwiftUI

/// Thread history drawer for switching or deleting persisted AI Coach conversations.
struct CoachThreadsSheet: View {
    @ObservedObject var store: CoachHarnessStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SpindleList {
                if store.threads.isEmpty {
                    Text("No saved conversations yet.")
                        .font(.subheadline)
                        .foregroundStyle(SpindlePalette.inkMuted)
                } else {
                    ForEach(store.threads) { thread in
                        Button {
                            store.activeThreadID = thread.id
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(thread.title)
                                    .font(.headline)
                                    .foregroundStyle(SpindlePalette.ink)
                                    .lineLimit(1)
                                let dateText = thread.updatedAt.formatted(.dateTime.month(.abbreviated).day())
                                Text("\(thread.messages.count) messages · \(dateText)")
                                    .font(.footnote)
                                    .foregroundStyle(SpindlePalette.inkMuted)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            let id = store.threads[idx].id
                            Task { await store.deleteThread(id: id) }
                        }
                    }
                }
            }
            .navigationTitle("Chats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        store.startNewThread()
                        dismiss()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
        }
    }
}
