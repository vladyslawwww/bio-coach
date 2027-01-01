import SpindleAnalytics
import SpindleDomain
import SwiftUI

extension AnatomyComparisonDetails {
    func waistProtocolConfirmation(for reading: BodyMeasurementReading) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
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
            .font(.footnote)
        }
    }

    @ViewBuilder
    func waistComparisonDetails(for waist: BodyMeasurementReading) -> some View {
        if let result = BodyMetricPercentileReference.waistBand(
            valueCentimetres: waist.value,
            ageBand: ageBand,
            sexCohort: sexCohort,
            measurementProtocol: waistProtocolReadingID == waist.id.uuidString ? .nhanes2017To2018 : nil
        ) {
            SpindleSurfaceCard {
                Text("Waist percentile").font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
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
