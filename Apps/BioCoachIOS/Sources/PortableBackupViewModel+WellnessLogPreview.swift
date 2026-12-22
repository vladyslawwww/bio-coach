import BioCoachDomain
import BioCoachPersistence

extension PortableBackupViewModel {
    func waterPreview(_ record: PortableBackup.Record) -> String {
        guard
            let log = decode(record, as: WaterIntakeLog.self),
            log.source == .manualEntry
        else { return "Water log details unavailable" }
        return "Water • \(log.amountMillilitres) ml • "
            + log.loggedAt.formatted(date: .abbreviated, time: .shortened)
    }

    func supplementPreview(_ record: PortableBackup.Record) -> String {
        guard
            let log = decode(record, as: SupplementIntakeLog.self),
            log.source == .manualEntry
        else { return "Supplement log details unavailable" }
        return "Supplement • \(log.scheduleName) • \(log.amount) \(log.unit)"
    }
}
