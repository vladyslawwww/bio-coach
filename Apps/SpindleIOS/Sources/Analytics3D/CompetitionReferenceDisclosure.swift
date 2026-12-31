import SpindleAnalytics
import SpindlePersistence
import SwiftUI

struct CompetitionReferenceDisclosure: View {
    @Environment(\.spindleSensorySafe) private var sensorySafe
    @State private var showResults = false
    @AppStorage(CompetitionBookmark.key) private var reference: String?
    @State private var loadFailed = false
    @State private var expanded = false
    @State private var archive: CompetitionArchive?
    @State private var lift = CompetitionArchive.Lift.bench

    var body: some View {
        DisclosureGroup("Exercise comparisons", isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                Text("OpenPowerlifting · public results").font(.headline)
                Button(reference == nil ? "Find a competition result" : "Change result") {
                    showResults = true
                }
                .accessibilityIdentifier("anatomy.findResult")
                if let reference {
                    savedResult(reference)
                    Button("Clear result") { self.reference = nil }
                        .accessibilityIdentifier("anatomy.clearResult")
                }
                CompetitionSources(reference: reference, archive: archive, lift: lift)
            }
        }
        .font(.subheadline)
        .accessibilityIdentifier("anatomy.exerciseComparison")
        .sheet(isPresented: $showResults) {
            CompetitionResultPicker(archive: $archive, reference: $reference)
                .environment(\.spindleSensorySafe, sensorySafe)
        }
        .task(id: expanded && reference != nil) {
            guard expanded, reference != nil, archive == nil else { return }
            loadFailed = false
            do {
                archive = try await CompetitionArchive.load()
            } catch {
                loadFailed = true
            }
        }
    }

    @ViewBuilder private func savedResult(_ reference: String) -> some View {
        if let archive, let entry = archive.entry(reference: reference) {
            comparison(entry, archive: archive)
        } else if loadFailed || archive != nil {
            Text("Saved reference unavailable in this archive. Select another result or clear it.")
        } else {
            ProgressView("Opening saved result")
        }
    }

    @ViewBuilder
    private func comparison(_ entry: CompetitionArchive.Entry, archive: CompetitionArchive) -> some View {
        CompetitionResultLabel(entry: entry)
        Picker("Lift", selection: $lift) {
            ForEach(CompetitionArchive.Lift.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .accessibilityIdentifier("anatomy.competitionLift")
        Text("\(entry.sex) · Ages \(entry.band) · \(entry.category) kg class")
        if let result = archive.placement(of: entry, lift: lift) {
            SpindleSurfaceCard {
                Text("Best \(lift.rawValue.lowercased()) · \(entry.best(lift).formatted()) kg")
                    .font(.headline)
                let rank = result.sample - result.below - result.equal + 1
                Text("Cohort rank · #\(rank)\(result.equal > 1 ? " (tied)" : "")")
            }
        } else {
            Text("Comparison unavailable. At least 100 matching competition entries are required.")
        }
    }
}
