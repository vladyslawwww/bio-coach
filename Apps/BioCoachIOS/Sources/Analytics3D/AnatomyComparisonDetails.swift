import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct AnatomyComparisonDetails: View {
    @AppStorage("analytics.population.ageBand") private var comparisonAgeBand = ""
    @AppStorage("analytics.population.sexCohort") private var comparisonSexCohort = ""
    @AppStorage("analytics.population.waistProtocolReadingID") private var waistProtocolReadingID = ""
    let readings: [BodyMeasurementReading]

    private var ageBand: ReferenceAgeBand? {
        ReferenceAgeBand(rawValue: comparisonAgeBand)
    }

    private var sexCohort: ReferenceSexCohort? {
        ReferenceSexCohort(rawValue: comparisonSexCohort)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            waistComparison
            exerciseComparisonDisclosure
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

            Text(
                "NHANES records male/female sex categories. This optional cohort choice stays on this device."
            )
            .font(.caption)
            Button("Clear comparison profile", role: .destructive) {
                comparisonAgeBand = ""
                comparisonSexCohort = ""
                waistProtocolReadingID = ""
            }
            .disabled(comparisonAgeBand.isEmpty && comparisonSexCohort.isEmpty)
        }
        .font(.subheadline)
        .accessibilityIdentifier("anatomy.waistComparison")
    }

    @ViewBuilder
    private var referenceCohortPickers: some View {
        Picker("Age group", selection: $comparisonAgeBand) {
            Text("Not set").tag("")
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

    private func waistProtocolConfirmation(for reading: BodyMeasurementReading) -> some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            Toggle(
                "This reading used the NHANES waist method",
                isOn: Binding(
                    get: { waistProtocolReadingID == reading.id.uuidString },
                    set: { waistProtocolReadingID = $0 ? reading.id.uuidString : "" }
                )
            )
            Text(
                "Tape at the iliac crest, level and uncompressed, at normal expiration. " +
                    "Self-measurements may differ from trained survey measurements."
            )
            .font(.caption)
        }
    }

    @ViewBuilder
    private func waistComparisonDetails(for waist: BodyMeasurementReading) -> some View {
        if let result = BodyMetricPercentileReference.waistBand(
            valueCentimetres: waist.value,
            ageBand: ageBand,
            sexCohort: sexCohort,
            measurementProtocol: waistProtocolReadingID == waist.id.uuidString ? .nhanes2017To2018 : nil
        ) {
            Text(
                "Waist percentile: \(result.band.displayName) for the selected group; not a health target."
            )
            .font(.subheadline)
            Text("\(result.source) · unweighted n = \(result.sampleSize)")
                .font(.caption)
            Text(result.protocolDescription)
                .font(.caption)
            Text("Survey-weighted reference estimate; sampling uncertainty is not shown.")
                .font(.caption)
            Text(result.sourceURL)
                .font(.caption2)
                .textSelection(.enabled)
            Text(result.protocolURL)
                .font(.caption2)
                .textSelection(.enabled)
        } else {
            if ageBand == nil || sexCohort == nil {
                Text("Choose both an age group and the source-matched cohort to see a comparison.")
                    .font(.subheadline)
            } else if waistProtocolReadingID != waist.id.uuidString {
                Text("Confirm this reading used the NHANES waist method before comparing.")
                    .font(.subheadline)
            }
        }
    }

    private var exerciseComparisonDisclosure: some View {
        DisclosureGroup("Exercise comparisons") {
            Text(
                "No exercise ranking is shown. Workout logs do not establish a tested competition lift " +
                    "or its equipment protocol, so those results are not comparable."
            )
            .font(.subheadline)
        }
        .font(.subheadline)
        .accessibilityIdentifier("anatomy.exerciseComparison")
    }
}
