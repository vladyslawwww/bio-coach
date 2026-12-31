import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
import SwiftUI

struct AnatomyComparisonDetails: View {
    @AppStorage(WaistComparisonPreference.ageBandKey) var comparisonAgeBand = ""
    @AppStorage(WaistComparisonPreference.sexCohortKey) var comparisonSexCohort = ""
    @AppStorage(WaistComparisonPreference.readingIDKey) var waistProtocolReadingID = ""
    @State private var surveyAgeBand: ReferenceAgeBand?
    let readings: [BodyMeasurementReading]

    var ageBand: ReferenceAgeBand? {
        ReferenceAgeBand(rawValue: comparisonAgeBand) ?? surveyAgeBand
    }

    var sexCohort: ReferenceSexCohort? {
        ReferenceSexCohort(rawValue: comparisonSexCohort)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            waistComparison
            CompetitionReferenceDisclosure()
        }
        .task {
            do {
                let profile = try await IntakeDraftStore.local.load(profileID: "primary")
                surveyAgeBand = profile.answer(for: .age).flatMap(Int.init)
                    .flatMap(ReferenceAgeBand.init(ageYears:))
            } catch {
                surveyAgeBand = nil
            }
        }
    }

    private var waistComparison: some View {
        DisclosureGroup("Waist comparison") {
            referenceCohortPickers

            if let waist = readings.first(where: { $0.kind == .waist }) {
                waistProtocolConfirmation(for: waist)
                waistComparisonDetails(for: waist)
            } else {
                Text("Log a waist measurement to see a comparison.")
                    .font(.subheadline)
            }

            Text("Your comparison profile stays on this device.").font(.footnote)
            Button("Clear comparison profile", role: .destructive) {
                comparisonAgeBand = ""
                comparisonSexCohort = ""
                waistProtocolReadingID = ""
            }
            .disabled(comparisonAgeBand.isEmpty && comparisonSexCohort.isEmpty && waistProtocolReadingID
                .isEmpty)
        }
        .font(.subheadline)
        .accessibilityIdentifier("anatomy.waistComparison")
    }

    @ViewBuilder
    private var referenceCohortPickers: some View {
        Picker("Age group", selection: $comparisonAgeBand) {
            Text(surveyAgeBand.map { "From Coach Survey (\($0.displayName))" } ?? "Not set").tag("")
            ForEach(ReferenceAgeBand.allCases, id: \.rawValue) { band in
                Text(band.displayName).tag(band.rawValue)
            }
        }
        .accessibilityIdentifier("anatomy.referenceAgeBand")
        Picker("NHANES sex cohort", selection: $comparisonSexCohort) {
            Text("Not set").tag("")
            ForEach(ReferenceSexCohort.allCases, id: \.rawValue) { cohort in
                Text(cohort.displayName).tag(cohort.rawValue)
            }
        }
        .accessibilityIdentifier("anatomy.referenceSexCohort")
    }
}
