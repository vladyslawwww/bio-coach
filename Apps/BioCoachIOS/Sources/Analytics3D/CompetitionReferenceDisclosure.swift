import SwiftUI

struct CompetitionReferenceDisclosure: View {
    var body: some View {
        DisclosureGroup("Exercise comparisons") {
            VStack(alignment: .leading, spacing: BioSpacing.xs) {
                Text("OpenPowerlifting · Public competition cohort").font(.headline)
                Text(
                    "Ranking unavailable. A judged lift must match age, sex, weight class, equipment " +
                        "and tested status. Workout logs lack that evidence."
                )
                Text("Full archive · 25 Dec 2026 · 4,109,268 competition entries · revision a3d94123")
                    .font(.caption)
                Text("Entries can include repeat competitors. No matching sample has been selected.")
                    .font(.caption)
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
        }
        .font(.subheadline)
        .accessibilityIdentifier("anatomy.exerciseComparison")
    }
}
