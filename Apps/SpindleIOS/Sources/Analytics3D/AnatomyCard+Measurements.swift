import SpindleAnalytics
import SpindleDomain
import SwiftUI

extension AnatomyCard {
    @ViewBuilder func measurements(_ snapshot: AnatomySnapshot) -> some View {
        if snapshot.readings.isEmpty {
            Text("Neutral proportions. No measurements recorded.").font(.footnote)
        } else {
            LazyVGrid(columns: Array(
                repeating: GridItem(.flexible()),
                count: typeSize.isAccessibilitySize ? 1 : 2
            )) {
                ForEach(snapshot.readings) { reading in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(reading.tapeMethod == nil ? reading.kind.displayName : "Body fat (estimate)")
                            .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                        let suffix = reading.kind.unit == "%" ? "%" : " " + reading.kind.unit
                        Text(reading.value.formatted(.number.precision(.fractionLength(0 ... 1))) + suffix)
                            .font(.headline).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10).background(SpindlePalette.surfaceSunken, in: .rect(cornerRadius: 12))
                    .accessibilityElement(children: .combine)
                }
            }
            DisclosureGroup("Measurement sources") {
                Text(
                    "This illustration uses your latest measurements. It cannot predict your shape."
                )
                ForEach(snapshot.readings) { reading in
                    VStack(alignment: .leading) {
                        Text(
                            "\(reading.kind.displayName) · \(reading.value.formatted()) \(reading.kind.unit)"
                        )
                        Text("\(reading.recordedAt.formatted()) · \(sourceName(reading.source))")
                        if let method = reading.tapeMethod {
                            Text(method == .navyMen ? "Navy Tape (men)" : "Navy Tape (women)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.subheadline)
            .accessibilityIdentifier("anatomy.sources")
        }
        AnatomyComparisonDetails(readings: snapshot.readings)
    }

    private func sourceName(_ source: DataSourceKind) -> String {
        switch source {
        case .appleHealth: "Apple Health"
        case .appleWatch: "Apple Watch"
        case .fitatuViaHealthKit: "Fitatu via Apple Health"
        case .fitatuImport: "Fitatu import"
        case .manualEntry: "Manual"
        }
    }
}
