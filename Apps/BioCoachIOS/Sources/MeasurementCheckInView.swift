import BioCoachDomain
import BioCoachSync
import PhotosUI
import SwiftUI

struct MeasurementCheckInView: View {
    @State private var store = MeasurementCheckInStore()
    @State private var weekdays: Set<Int> = []
    @State private var scheduleTime = Calendar.current.date(from: DateComponents(hour: 8)) ?? .now
    @State private var weight = ""
    @State private var waist = ""
    @State private var hip = ""
    @State private var appleHealthWeight: BodyMassSample?
    @State private var skipsPhoto = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var draftPhotoIDs: [UUID] = []
    @State private var draftCheckInID = UUID()
    @State private var now = Date.now
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Reminder schedule") {
                    ForEach(1 ... 7, id: \.self) { day in
                        Toggle(
                            Calendar.current.weekdaySymbols[day - 1],
                            isOn: Binding(get: { weekdays.contains(day) }, set: { enabled in
                                if enabled {
                                    weekdays.insert(day)
                                } else {
                                    weekdays.remove(day)
                                }
                            })
                        )
                    }
                    DatePicker("Check-in time", selection: $scheduleTime, displayedComponents: .hourAndMinute)
                    Button("Save schedule") {
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: scheduleTime)
                        Task {
                            await store.saveSchedule(
                                weekdays: weekdays,
                                minuteOfDay: (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                            )
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.measurementSaveSchedule)
                }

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

                if let status = store.status {
                    Text(status).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Measurements")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onChange(of: selectedPhoto) { _, item in
                Task {
                    guard let item else { return }
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self) else {
                            store.photoImportFailed()
                            return
                        }
                        if let id = await store.savePhoto(data, checkInID: draftCheckInID, capturedAt: now) {
                            draftPhotoIDs.append(id)
                        }
                    } catch {
                        store.photoImportFailed()
                    }
                }
            }
            .task {
                await store.refresh()
                weekdays = store.snapshot.schedule?.weekdays ?? []
                now = .now
            }
        }
    }

    init(dataSource: (any HealthDataSourceProtocol)? = nil) {
        _store = State(initialValue: MeasurementCheckInStore(healthSource: dataSource))
    }
}
