import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct AnatomyComparisonDetails: View {
    @AppStorage(WaistComparisonPreference.ageBandKey) private var comparisonAgeBand = ""
    @AppStorage(WaistComparisonPreference.sexCohortKey) private var comparisonSexCohort = ""
    @AppStorage(WaistComparisonPreference.readingIDKey) private var waistProtocolReadingID = ""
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
            CompetitionReferenceDisclosure()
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

            Text("Your comparison profile stays on this device.").font(.caption)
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
            BioSurfaceCard {
                Text("Waist percentile").font(.caption).foregroundStyle(.secondary)
                Text(result.band.displayName).font(.title3.bold())
            }
            AnalyticsSources {
                Text(result.source).font(.headline)
                Text("Unweighted sample · \(result.sampleSize)")
                Text(result.protocolDescription)
                Text("Survey weights adjust the estimate. The band omits sampling uncertainty.")
                citation("Survey data", result.sourceURL)
                citation("Measurement protocol", result.protocolURL)
            }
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

    @ViewBuilder private func citation(_ label: String, _ path: String) -> some View {
        if let url = URL(string: path) {
            Link(label, destination: url)
        }
    }
}
