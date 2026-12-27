import BioCoachDomain
import BioCoachPersistence

extension PortableBackupViewModel {
    func planPreview(for record: PortableBackup.Record) -> String {
        if record.id.hasPrefix("starter-week:"), let week = decode(record, as: StarterWeek.self) {
            return "Starter week • \(week.sessions.count) planned sessions"
        }
        if record.id.hasPrefix("change:"), let change = decode(record, as: ActivityPlanChange.self) {
            let activity = change.after?.activityKind ?? change.before.activityKind
            return "Plan change • \(String(describing: activity)) • "
                + change.changedAt.formatted(date: .abbreviated, time: .shortened)
        }
        if let plan = decode(record, as: PlannedActivityBlock.self) {
            return "\(String(describing: plan.activityKind)) • "
                + plan.startDate.formatted(date: .abbreviated, time: .shortened)
        }
        return "Plan details unavailable"
    }
}
