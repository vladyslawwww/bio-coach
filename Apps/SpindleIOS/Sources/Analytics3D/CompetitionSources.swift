import SpindleAnalytics
import SwiftUI

struct CompetitionSources: View {
    let reference: String?
    let archive: CompetitionArchive?
    let lift: CompetitionArchive.Lift

    var body: some View {
        AnalyticsSources {
            Text("OpenPowerlifting · public competition cohort").font(.headline)
            Text("2025 sanctioned IPF affiliate meets · raw full power · adults with exact ages")
            Text("Tested division only. Individual drug tests are unknown. Gym sets are excluded.")
            Text(
                "Only the reference is saved locally. Selecting a result does not claim it as yours."
            )
            .font(.footnote)
            if let reference, let archive, let entry = archive.entry(reference: reference) {
                Text("Result reference · \(reference)").textSelection(.enabled)
                if let result = archive.placement(of: entry, lift: lift) {
                    Text(
                        "\(result.sample) entries · \(result.below) below · \(result.equal) tied"
                    )
                    Text("Includes this result. Competitors may appear at multiple meets.")
                }
            }
            provenance
        }
    }

    private var provenance: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            Text("OpenIPF · 25 dec 2026 · revision a3d94123 · 25,035 eligible entries")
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
        .font(.footnote)
    }
}
