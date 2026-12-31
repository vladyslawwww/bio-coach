import SpindleAnalytics
import SpindleDomain
import SwiftUI

extension BodyMetricsSheet {
    var bodyCompositionSection: some View {
        let bmi = HistoricalAnalytics3DEngine.bodyMassIndexTrend(measurements: measurements.snapshot).last
        let weightTrend = HistoricalAnalytics3DEngine.computeWeightTrend(
            readings: measurements.snapshot.dailyWeighIns(through: health.now(), calendar: health.calendar)
        ).last
        return Section("Body composition") {
            metricRow("Weight", value: weightTrend?.scaleWeightKg, unit: "kg")
            metricRow("BMI", value: bmi?.primaryValue, unit: "")
            let bodyFat = measurements.snapshot.selectedTrend(for: .bodyFatPercent).last
            let fatLabel = bodyFat?.tapeMethod == nil ? "Body Fat" : "Est. Body Fat (Tape)"
            metricRow(fatLabel, value: latestReading(.bodyFatPercent), unit: "%")
            metricRow("Est. Muscle Mass", value: latestReading(.estimatedMuscleMass), unit: "kg")
            if let weightTrend {
                metricRow("Smoothed Weight", value: weightTrend.trendWeightKg, unit: "kg")
            }
        }
    }

    func measurementField(_ kind: BodyMeasurementKind) -> some View {
        SpindleDecimalInputRow(
            label: "\(kind.displayName) (\(kind.unit))",
            placeholder: latestReading(kind).map { String(format: "%.1f", $0) } ?? kind.unit,
            text: Binding(
                get: { measurementText[kind, default: ""] },
                set: {
                    measurementText[kind] = $0
                    if [.height, .waist, .neck, .hip, .bodyFatPercent].contains(kind) {
                        if
                            kind != .bodyFatPercent,
                            appliedTapeMethod != nil
                        {
                            measurementText[.bodyFatPercent] = nil
                        }
                        appliedTapeMethod = nil
                    }
                }
            )
        )
    }

    var tapeEstimateControls: some View {
        DisclosureGroup("Estimate body fat from tape") {
            Picker("Formula", selection: $tapeMethod) {
                Text("Choose formula").tag(nil as BodyFatTapeMethod?)
                Text("Navy men").tag(Optional(BodyFatTapeMethod.navyMen))
                Text("Navy women").tag(Optional(BodyFatTapeMethod.navyWomen))
            }
            if let tapeMethod {
                Text(tapeMethod == .navyMen
                    ? "Use neck and abdomen at the navel. Saved height fills in if the height field is blank."
                    : "Use neck, natural waist and hips at the widest point. Saved height can fill in.")
                    .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                Button("Use tape estimate") { applyTapeEstimate(tapeMethod) }
            }
        }
    }

    private func applyTapeEstimate(_ method: BodyFatTapeMethod) {
        guard var values = parsedMeasurements() else { return }
        values[.height] = values[.height] ?? latestReading(.height)
        guard let estimate = CircumferenceBodyFat.estimate(method: method, measurements: values) else {
            saveError = "Check your height and tape measurements for the selected formula."
            return
        }
        measurementText[.bodyFatPercent] = String(format: "%.2f", estimate)
        appliedTapeMethod = method
        saveError = nil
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
