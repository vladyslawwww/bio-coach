import BioCoachDomain
import BioCoachPersistence

extension PortableBackupViewModel {
    func measurementPreview(_ record: PortableBackup.Record) -> String {
        guard let checkIn = decode(record, as: MeasurementCheckIn.self) else {
            return "Measurement details unavailable"
        }
        let readings = checkIn.readings.filter { $0.source == .manualEntry }.map {
            "\(String(describing: $0.kind)): \($0.value.formatted()) \($0.kind.unit)"
        }
        return readings.isEmpty ? "Measurement check-in • no manual readings" : readings
            .joined(separator: " • ")
    }

    func selectionPreview(_ record: PortableBackup.Record) -> String {
        guard let selection = decode(record, as: MeasurementReadingSelection.self) else {
            return "Measurement selection details unavailable"
        }
        return "Selected \(String(describing: selection.kind)) reading • "
            + String(selection.readingID.uuidString.prefix(8))
    }
}
