import BioCoachAnalytics
import SwiftUI

struct CompetitionResultPicker: View {
    @Binding var archive: CompetitionArchive?
    @Binding var reference: String?
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var failed = false
    @State private var meets: [String: [CompetitionArchive.Entry]] = [:]

    private var matches: [String] {
        let keys = meets.keys.sorted()
        guard !query.isEmpty else { return keys }
        return keys.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            meetList
                .navigationTitle("2025 meets")
                .searchable(text: $query, prompt: "Meet or start date (YYYY-MM-DD)")
                .toolbar {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("competition.cancel")
                }
        }
        .task { await loadMeets() }
    }

    private var meetList: some View {
        SpindleList {
            if failed {
                Text("The competition archive could not be opened. Personal history is still available.")
            } else if meets.isEmpty {
                ProgressView("Opening local results")
            } else if matches.isEmpty {
                Text("No eligible meets found. Search by meet name or start date.")
            } else {
                ForEach(matches, id: \.self) { key in
                    NavigationLink(key) {
                        CompetitionMeetResultsView(
                            entries: meets[key] ?? [],
                            archive: archive
                        ) { selected in
                            reference = selected
                            dismiss()
                        }
                    }
                    .accessibilityIdentifier("competition.meet.\(key)")
                }
            }
        }
    }

    private func loadMeets() async {
        do {
            if archive == nil {
                archive = try await CompetitionArchive.load()
            }
            if let archive {
                meets = Dictionary(grouping: archive.entries) { "\($0.date) · \($0.meet)" }
            }
        } catch {
            failed = true
        }
    }
}
