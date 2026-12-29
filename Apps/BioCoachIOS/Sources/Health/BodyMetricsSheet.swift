import BioCoachAnalytics
import BioCoachDomain
import PhotosUI
import SwiftUI

/// Body measurements, EWMA trend weight, and local-only progress photo logging sheet.
struct BodyMetricsSheet: View {
    @Bindable var measurements: MeasurementCheckInStore
    let onSaved: (String) -> Void
    @Environment(\.dismiss) var dismiss

    @State var weightText = ""
    @State var bodyFatText = ""
    @State var waistText = ""
    @State var hipText = ""
    @State var selectedPhotoItem: PhotosPickerItem?
    @State var pendingPhotoData: Data?
    @State var photoLoadToken = 0
    @State var isLoadingPhoto = false
    @State var saveError: String?
    @State var isSaving = false

    private var trendPoints: [WeightTrendPoint] {
        HistoricalAnalytics3DEngine.computeWeightTrend(
            readings: measurements.snapshot.selectedTrend(for: .weight)
        )
    }

    struct SavedPhotoEntry: Identifiable {
        let checkInID: UUID
        let photoID: UUID
        let date: Date
        var id: UUID {
            photoID
        }
    }

    var savedPhotoEntries: [SavedPhotoEntry] {
        measurements.snapshot.checkIns
            .sorted { $0.scheduledAt > $1.scheduledAt }
            .flatMap { checkIn in
                checkIn.progressPhotoIDs.map {
                    SavedPhotoEntry(checkInID: checkIn.id, photoID: $0, date: checkIn.scheduledAt)
                }
            }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let saveError {
                    Section {
                        Text(saveError)
                            .font(.caption)
                            .foregroundStyle(BioColor.physique)
                    }
                }
                if let latest = trendPoints.last {
                    Section("Smoothed Trend Weight") {
                        HStack {
                            metricColumn(
                                title: "Scale",
                                value: String(format: "%.1f kg", latest.scaleWeightKg)
                            )
                            Spacer()
                            metricColumn(
                                title: "EWMA Trend",
                                value: String(format: "%.1f kg", latest.trendWeightKg)
                            )
                            Spacer()
                            let diff = latest.scaleWeightKg - latest.trendWeightKg
                            metricColumn(title: "Variance", value: String(format: "%+.1f kg", diff))
                        }
                        .padding(.vertical, 2)
                    }
                }
                Section("Log Measurements") {
                    BioDecimalInputRow(label: "Weight (kg)", placeholder: "e.g. 79.4", text: $weightText)
                    BioDecimalInputRow(label: "Body Fat (%)", placeholder: "e.g. 15.2", text: $bodyFatText)
                    BioDecimalInputRow(label: "Waist (cm)", placeholder: "e.g. 82.0", text: $waistText)
                    BioDecimalInputRow(label: "Hip (cm)", placeholder: "e.g. 98.5", text: $hipText)
                }
                photoPickerSection
                photoGallerySection
            }
            .navigationTitle("Body & Photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await saveEntry() } }
                        .disabled(isSaving || isLoadingPhoto || !hasAnyInput)
                }
            }
            .onAppear(perform: prefillLatest)
            .onChange(of: selectedPhotoItem) { _, item in Task { await loadSelectedPhoto(item) } }
        }
    }

    private var hasAnyInput: Bool {
        parseDecimal(weightText) != nil
            || parseDecimal(bodyFatText) != nil
            || parseDecimal(waistText) != nil
            || parseDecimal(hipText) != nil
            || pendingPhotoData != nil
    }

    private func metricColumn(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.system(.subheadline, design: .rounded, weight: .bold)).monospacedDigit()
        }
    }

    private func prefillLatest() {
        weightText = latestFormatted(.weight)
        bodyFatText = latestFormatted(.bodyFatPercent)
        waistText = latestFormatted(.waist)
        hipText = latestFormatted(.hip)
    }

    private func latestFormatted(_ kind: BodyMeasurementKind) -> String {
        measurements.snapshot.selectedTrend(for: kind).last.map { String(format: "%.1f", $0.value) } ?? ""
    }

    func parseDecimal(_ raw: String) -> Double? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(
            of: ",",
            with: "."
        )
        guard let val = Double(cleaned), val.isFinite, val > 0 else { return nil }
        return val
    }
}
