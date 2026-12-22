import BioCoachPersistence

func portableBackupConflictTitle(for conflict: PortableBackup.Conflict) -> String {
    switch conflict.imported.category {
    case .profile: "Profile answers"
    case .settings: "Personal settings"
    case .plans:
        if conflict.imported.id.hasPrefix("starter-week:") {
            "Starter week"
        } else if conflict.imported.id.hasPrefix("change:") {
            "Plan history"
        } else {
            "Planned activity"
        }
    case .logs: portableBackupLogConflictTitle(for: conflict.imported.id)
    case .gyms:
        conflict.imported.id.hasPrefix("membership:") ? "Gym membership" : "Gym profile"
    case .equipment:
        conflict.imported.id.hasPrefix("machine-photo:") ? "Equipment photo" : "Equipment"
    case .exercises: "Exercise library"
    }
}

private func portableBackupLogConflictTitle(for id: String) -> String {
    if id.hasPrefix("daily-check-in:") {
        "Daily check-in"
    } else if id.hasPrefix("workout:") {
        "Workout log"
    } else if id.hasPrefix("water:") {
        "Water log"
    } else if id.hasPrefix("supplement:") {
        "Supplement log"
    } else if id.hasPrefix("measurement-selection:") {
        "Measurement selection"
    } else if id.hasPrefix("measurement:") {
        "Measurement check-in"
    } else if id.hasPrefix("progress-photo:") {
        "Progress photo"
    } else {
        "Health log"
    }
}
