import BioCoachDomain
import SwiftUI

extension MeasurementCheckInView {
    var weightTrendSection: some View {
        Section("Weight trend") {
            ForEach(store.snapshot.checkIns.sorted { $0.scheduledAt > $1.scheduledAt }) { checkIn in
                let readings = checkIn.readings.filter { $0.kind == .weight }
                ForEach(readings) { reading in
                    Button {
                        Task { await store.select(reading) }
                    } label: {
                        HStack {
                            let value = reading.value.formatted(.number.precision(.fractionLength(1)))
                            let source = reading.source == .manualEntry ? "Manual" : "Apple Health"
                            Text("\(value) kg · \(source)")
                            Spacer()
                            if
                                store.snapshot.selectedTrend(for: .weight)
                                    .contains(where: { $0.id == reading.id })
                            {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                            }
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.measurementSelectReading)
                }
            }
            Text("Only the selected reading from each check-in appears in the trend.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    var photoSection: some View {
        Section("Progress photos · stored on this device") {
            let photoRows = store.snapshot.checkIns.flatMap { checkIn in
                checkIn.progressPhotoIDs.map { (checkIn.id, $0) }
            }
            ForEach(Array(zip(photoRows.indices, photoRows)), id: \.0) { _, row in
                if let image = store.photoImages[row.1] {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180)
                        .accessibilityIdentifier(AccessibilityID.measurementPhoto)
                }
                Button("Delete photo", role: .destructive) {
                    Task { await store.deletePhoto(row.1, checkInID: row.0) }
                }
                .accessibilityIdentifier(AccessibilityID.measurementDeletePhoto)
            }
            if
                photoRows.count > 1, let first = store.photoImages[photoRows[0].1],
                let second = store.photoImages[photoRows[1].1]
            {
                HStack {
                    Image(uiImage: first).resizable().scaledToFit()
                    Image(uiImage: second).resizable().scaledToFit()
                }.frame(maxHeight: 160)
            }
            Text("Photos are excluded from coach requests and sync.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}
