import BioCoachPersistence

extension PortableBackupViewModel {
    func dailyCheckInPreview(_ record: PortableBackup.Record) -> String {
        guard let checkIn = decode(record, as: PortableDailyCheckInPreview.self) else {
            return "Daily check-in details unavailable"
        }
        var details: [String] = []
        if let mood = checkIn.mood {
            details.append("Mood \(mood.moodScore)/5 • energy \(mood.energyScore)/5")
        }
        if let sleep = checkIn.sleep {
            details.append("Sleep \(sleep.durationHours.formatted()) h")
        }
        if let nutrition = checkIn.nutrition {
            let summary = "Nutrition \(nutrition.caloriesKcal) kcal • "
                + "\(nutrition.proteinGrams.formatted()) g protein"
            details.append(summary)
        }
        return details.isEmpty ? "Daily check-in" : details.joined(separator: " • ")
    }

    func progressPhotoPreview(_ record: PortableBackup.Record) -> String {
        "Progress photo • \(record.photos[.progress]?.count ?? 0) bytes"
    }
}
