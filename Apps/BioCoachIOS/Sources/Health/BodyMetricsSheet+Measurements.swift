import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension BodyMetricsSheet {
    var bodyCompositionSection: some View {
        let bmi = HistoricalAnalytics3DEngine.bodyMassIndexTrend(measurements: measurements.snapshot).last
        let weightTrend = HistoricalAnalytics3DEngine.computeWeightTrend(
            readings: measurements.snapshot.selectedTrend(for: .weight)
        ).last
        return Section("Body Composition") {
            metricRow("Weight", value: weightTrend?.scaleWeightKg, unit: "kg")
            metricRow("BMI", value: bmi?.primaryValue, unit: "")
            metricRow("Body Fat", value: latestReading(.bodyFatPercent), unit: "%")
            metricRow("Est. Muscle Mass", value: latestReading(.estimatedMuscleMass), unit: "kg")
            if let weightTrend {
                metricRow("Smoothed Weight", value: weightTrend.trendWeightKg, unit: "kg")
            }
        }
    }

    func measurementField(_ kind: BodyMeasurementKind) -> some View {
        BioDecimalInputRow(
            label: "\(kind.displayName) (\(kind.unit))",
            placeholder: latestReading(kind).map { String(format: "%.1f", $0) } ?? kind.unit,
            text: Binding(
                get: { measurementText[kind, default: ""] },
                set: { measurementText[kind] = $0 }
            )
        )
    }

    func parsedMeasurements() -> [BodyMeasurementKind: Double]? {
        var values: [BodyMeasurementKind: Double] = [:]
        for (kind, raw) in measurementText {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            guard
                let value = Double(trimmed.replacingOccurrences(of: ",", with: ".")),
                kind.accepts(value)
            else {
                saveError = "Check your \(kind.displayName.lowercased()) entry."
                return nil
            }
            values[kind] = value
        }
        return values
    }

    private func latestReading(_ kind: BodyMeasurementKind) -> Double? {
        measurements.snapshot.selectedTrend(for: kind).last?.value
    }

    private func metricRow(_ title: String, value: Double?, unit: String) -> some View {
        let text = value
            .map { String(format: "%.1f", $0) + (unit.isEmpty || unit == "%" ? unit : " \(unit)") }
        return LabeledContent(title, value: text ?? "No data")
    }
}
