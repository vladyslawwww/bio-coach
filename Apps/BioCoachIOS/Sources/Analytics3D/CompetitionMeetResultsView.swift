import BioCoachAnalytics
import SwiftUI

struct CompetitionMeetResultsView: View {
    let entries: [CompetitionArchive.Entry]
    let archive: CompetitionArchive?
    let onSelect: (String?) -> Void

    private var sortedEntries: [CompetitionArchive.Entry] {
        entries.sorted { ($0.sex, $0.weight) < ($1.sex, $1.weight) }
    }

    var body: some View {
        SpindleList {
            Section("Save a result by weigh-in and best lifts") {
                ForEach(sortedEntries.indices, id: \.self) { index in
                    let entry = sortedEntries[index]
                    Button {
                        onSelect(archive?.reference(for: entry))
                    } label: {
                        CompetitionResultLabel(entry: entry)
                    }
                    .accessibilityIdentifier("competition.result.\(index)")
                }
            }
        }
        .navigationTitle("Meet results")
    }
}

struct CompetitionResultLabel: View {
    let entry: CompetitionArchive.Entry

    var body: some View {
        VStack(alignment: .leading) {
            Text("\(entry.date) · \(entry.meet)").font(.footnote)
            Text("\(entry.sex) · Age \(entry.age) · Weigh-in \(entry.weight.formatted()) kg")
            Text(
                "Squat \(entry.squat.formatted()) · Bench \(entry.bench.formatted())" +
                    " · Deadlift \(entry.deadlift.formatted()) kg"
            )
        }
        .accessibilityElement(children: .combine)
    }
}
