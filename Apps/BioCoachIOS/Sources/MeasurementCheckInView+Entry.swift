import BioCoachDomain
import PhotosUI
import SwiftUI

extension MeasurementCheckInView {
    var entrySection: some View {
        Section("Scheduled check-in") {
            Text(store.snapshot.schedule?.isScheduled(on: now) == true
                ? "Your check-in is scheduled for today."
                : "This check-in stays available whenever you are ready.")
                .font(.footnote).foregroundStyle(.secondary)
            TextField("Weight (kg)", text: $weight).keyboardType(.decimalPad)
                .accessibilityIdentifier(AccessibilityID.measurementWeight)
            TextField("Waist (cm)", text: $waist).keyboardType(.decimalPad)
                .accessibilityIdentifier(AccessibilityID.measurementWaist)
            TextField("Hip (cm)", text: $hip).keyboardType(.decimalPad)
                .accessibilityIdentifier(AccessibilityID.measurementHip)
            Button("Compare Apple Health weigh-in") {
                Task { appleHealthWeight = await store.latestAppleHealthWeight(near: now) }
            }
            .accessibilityIdentifier(AccessibilityID.measurementImportHealthWeight)
            if let appleHealthWeight {
                let value = appleHealthWeight.weightKg
                    .formatted(.number.precision(.fractionLength(1)))
                let time = appleHealthWeight.recordedAt.formatted(
                    date: .abbreviated,
                    time: .shortened
                )
                Text("Apple Health · \(value) kg · \(time)")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            PhotosPicker("Add progress photo", selection: $selectedPhoto, matching: .images)
                .accessibilityIdentifier(AccessibilityID.measurementChoosePhoto)
            Toggle("Skip photo this time", isOn: $skipsPhoto)
                .accessibilityIdentifier(AccessibilityID.measurementSkipPhoto)
            Button("Complete measurements") {
                Task {
                    await store.saveCheckIn(MeasurementEntryDraft(
                        id: draftCheckInID,
                        date: now,
                        weight: Double(weight),
                        waist: Double(waist),
                        hip: Double(hip),
                        appleHealthWeight: appleHealthWeight,
                        photoIDs: draftPhotoIDs,
                        skippedPhoto: skipsPhoto
                    ))
                    weight = ""; waist = ""; hip = ""
                    appleHealthWeight = nil
                    draftPhotoIDs = []; draftCheckInID = UUID(); skipsPhoto = false
                }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.measurementComplete)
        }
    }
}
