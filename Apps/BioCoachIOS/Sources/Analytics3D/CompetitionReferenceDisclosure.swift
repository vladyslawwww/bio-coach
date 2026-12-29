import BioCoachAnalytics
import BioCoachPersistence
import SwiftUI

struct CompetitionReferenceDisclosure: View {
    @Environment(\.bioSensorySafe) private var sensorySafe
    @State private var showResults = false
    @AppStorage(CompetitionBookmark.key) private var reference: String?
    @State private var loadFailed = false
    @State private var expanded = false
    @State private var archive: CompetitionArchive?
    @State private var lift = CompetitionArchive.Lift.bench

    var body: some View {
        DisclosureGroup("Exercise comparisons", isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: BioSpacing.sm) {
                Text("OpenPowerlifting · Public competition cohort").font(.headline)
                Text("2025 sanctioned IPF affiliate meets · Raw full power · Adults with exact ages")
                Text("Tested division only. Individual drug tests are unknown. Gym sets are excluded.")
                Text("Only the reference is saved locally. Selecting a result does not claim it as yours.")
                    .font(.caption)
                Button(reference == nil ? "Find a competition result" : "Change result") {
                    showResults = true
                }
                .accessibilityIdentifier("anatomy.findResult")
                if let reference {
                    savedResult(reference)
                    Button("Clear result") { self.reference = nil }
                        .accessibilityIdentifier("anatomy.clearResult")
                }
                provenance
            }
        }
        .font(.subheadline)
        .accessibilityIdentifier("anatomy.exerciseComparison")
        .sheet(isPresented: $showResults) {
            CompetitionResultPicker(archive: $archive, reference: $reference)
                .environment(\.bioSensorySafe, sensorySafe)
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
        if let reference = archive.reference(for: entry) {
            Text("Result reference · \(reference)").font(.caption).textSelection(.enabled)
        }
        Picker("Lift", selection: $lift) {
            ForEach(CompetitionArchive.Lift.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .accessibilityIdentifier("anatomy.competitionLift")
        Text("\(entry.sex) · Ages \(entry.band) · \(entry.category) kg class")
        if let result = archive.placement(of: entry, lift: lift) {
            Text("Best \(lift.rawValue.lowercased()) · \(entry.best(lift).formatted()) kg")
                .font(.headline)
            Text(
                "Of \(result.sample) matching entries, \(result.below) lifted less and \(result.equal) tied."
            )
            Text("Includes this result. Competitors may appear at multiple meets.").font(.caption)
        } else {
            Text("Comparison unavailable. At least 100 matching competition entries are required.")
        }
    }

    private var provenance: some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            Text("OpenIPF · 25 Dec 2026 · revision a3d94123 · 25,035 eligible entries")
            if let source = URL(string: "https://openpowerlifting.gitlab.io/opl-csv/bulk-csv.html") {
                Link("OpenPowerlifting data archive", destination: source)
                    .accessibilityIdentifier("anatomy.competitionSource")
            }
            if let license = URL(
                string: "https://gitlab.com/openpowerlifting/opl-data/-/blob/main/LICENSE-DATA"
            ) {
                Link("Public domain data license", destination: license)
                    .accessibilityIdentifier("anatomy.competitionLicense")
            }
        }
        .font(.caption)
    }
}
