import SpindleDomain
import SpindlePersistence
import SwiftUI

/// Recent alcohol, medication, nicotine, and other entries with delete and undo.
struct LifestyleHistorySection: View {
    let refreshID: Int
    @State private var entries: [CoachHealthRecord] = []
    @State private var removed: CoachHealthRecord?
    @State private var error: String?

    var body: some View {
        Section("Recent entries") {
            if removed != nil {
                Button("Undo delete", systemImage: "arrow.uturn.backward") { Task { await restore() } }
            }
            if let error {
                Text(error).foregroundStyle(SpindlePalette.inkMuted)
            } else if entries.isEmpty {
                Text("Nothing logged yet.").foregroundStyle(SpindlePalette.inkMuted)
            }
            ForEach(entries.prefix(30)) { entry in
                row(entry).swipeActions {
                    Button("Delete", role: .destructive) { Task { await delete(entry) } }
                }
            }
        }
        .task(id: refreshID) { await reload() }
    }

    private func row(_ entry: CoachHealthRecord) -> some View {
        VStack(alignment: .leading) {
            Text([entry.name, entry.notes].compactMap(\.self).joined(separator: " · "))
            HStack {
                if let quantity = entry.quantity {
                    Text("\(quantity.value.formatted()) \(quantity.unit)")
                }
                Text(entry.recordedAt, format: .dateTime.day().month().hour().minute())
            }
            .font(.footnote)
            .foregroundStyle(SpindlePalette.inkMuted)
        }
        .accessibilityElement(children: .combine)
    }

    private func reload() async {
        do {
            entries = try await CoachHealthRecordRepository.local.records()
                .filter { $0.category == .lifestyle }
                .sorted { $0.recordedAt > $1.recordedAt }
            error = nil
        } catch { self.error = "Could not read your saved entries." }
    }

    private func delete(_ entry: CoachHealthRecord) async {
        if await replace(entry.id, expected: entry, with: nil) {
            removed = entry
        }
    }

    private func restore() async {
        if let entry = removed, await replace(entry.id, expected: nil, with: entry) {
            removed = nil
        }
    }

    private func replace(
        _ id: UUID, expected: CoachHealthRecord?, with next: CoachHealthRecord?
    ) async -> Bool {
        do {
            let changed = try await CoachHealthRecordRepository.local.replace(
                id: id, expected: expected, with: next
            )
            await reload()
            return changed
        } catch {
            self.error = "Could not update this entry."
            return false
        }
    }
}
