import BioCoachAnalytics
import BioCoachDomain
import PhotosUI
import SwiftUI

/// Body measurements, EWMA trend weight, and local-only progress photo logging sheet.
struct BodyMetricsSheet: View {
    @Bindable var measurements: MeasurementCheckInStore
    @Bindable var health: HealthStore
    let goals: ProgressGoalStore
    let onSaved: (String) -> Void
    @Environment(\.dismiss) var dismiss

    @State var tapeMethod: BodyFatTapeMethod?
    @State var appliedTapeMethod: BodyFatTapeMethod?
    @State var measurementText: [BodyMeasurementKind: String] = [:]
    @State var selectedPhotoItem: PhotosPickerItem?
    @State var pendingPhotoData: Data?
    @State var photoLoadToken = 0
    @State var isLoadingPhoto = false
    @State var saveError: String?
    @State var isSaving = false

    static let essentialMeasures: [BodyMeasurementKind] = [.weight, .bodyFatPercent, .estimatedMuscleMass]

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
                bodyCompositionSection
                Section("Log Measurements") {
                    ForEach(Self.essentialMeasures, id: \.self) { kind in
                        measurementField(kind)
                    }
                    DisclosureGroup("Height & Circumferences") {
                        ForEach(
                            BodyMeasurementKind.allCases.filter { !Self.essentialMeasures.contains($0) },
                            id: \.self
                        ) {
                            measurementField($0)
                        }
                        tapeEstimateControls
                    }
                }
                photoPickerSection
                WeightReviewSection(report: BodyWeightReview.build(
                    measurements: measurements.snapshot,
                    nutrition: health.snapshots,
                    referenceDate: health.now(),
                    calendar: health.calendar
                ), goals: goals)
                photoGallerySection
            }
            .navigationTitle("Body & Photos")
            .navigationBarTitleDisplayMode(.inline)
            .bioKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await saveEntry() } }
                        .disabled(isSaving || isLoadingPhoto || !hasAnyInput)
                }
            }
            .onChange(of: selectedPhotoItem) { _, item in Task { await loadSelectedPhoto(item) } }
        }
    }

    private var hasAnyInput: Bool {
        !measurementText.values.allSatisfy(\.isEmpty) || pendingPhotoData != nil
    }
}
