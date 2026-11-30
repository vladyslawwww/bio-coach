import BioCoachDomain
import BioCoachSync
import PhotosUI
import SwiftUI

struct MeasurementCheckInView: View {
    @State var store = MeasurementCheckInStore()
    @State var weekdays: Set<Int> = []
    @State var scheduleTime = Calendar.current.date(from: DateComponents(hour: 8)) ?? .now
    @State var weight = ""
    @State var waist = ""
    @State var hip = ""
    @State var appleHealthWeight: BodyMassSample?
    @State var skipsPhoto = false
    @State var selectedPhoto: PhotosPickerItem?
    @State var draftPhotoIDs: [UUID] = []
    @State var draftCheckInID = UUID()
    @State var now = Date.now
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            Form {
                scheduleSection

                entrySection

                weightTrendSection

                photoSection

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
