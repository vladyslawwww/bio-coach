import BioCoachPersistence

extension PortableBackupViewModel {
    func logPreview(for record: PortableBackup.Record) -> String {
        switch record.id {
        case let id where id.hasPrefix("daily-check-in:"):
            dailyCheckInPreview(record)
        case let id where id.hasPrefix("workout:"):
            workoutPreview(record)
        case let id where id.hasPrefix("water:"):
            waterPreview(record)
        case let id where id.hasPrefix("supplement:"):
            supplementPreview(record)
        case let id where id.hasPrefix("measurement:"):
            measurementPreview(record)
        case let id where id.hasPrefix("measurement-selection:"):
            selectionPreview(record)
        case let id where id.hasPrefix("progress-photo:"):
            progressPhotoPreview(record)
        default:
            "Log details unavailable"
        }
    }
}
