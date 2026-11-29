import BioCoachDomain
import Foundation

extension HealthStore {
    func saveCheckIn() async {
        guard let repository else { return }
        let mood = MoodCheckIn(moodScore: manualMood, energyScore: manualEnergy, stressScore: manualStress)
        let nutrition = savesNutrition ? DailyNutrition(
            caloriesKcal: manualCalories,
            proteinGrams: manualProtein,
            carbsGrams: manualCarbs,
            fatGrams: manualFat,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 160,
            source: .manualEntry
        ) : nil
        let updated = DailyHealthSnapshot(
            id: dayId,
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: nutrition,
            mood: mood
        )
        do {
            try await repository.upsert(updated)
            local.removeAll { $0.id == updated.id }
            local.append(updated)
            updateSnapshots()
            isEditingCheckIn = false
            isDeleted = false
            deletedSnapshotBackup = nil
        } catch {
            bannerMessage = "Could not save the check-in."
        }
    }

    func startEditing() {
        fillEditor(from: local.first { $0.id == dayId })
        isEditingCheckIn = true
    }

    func cancelEditing() {
        isEditingCheckIn = false
    }

    func deleteCheckIn() async {
        guard let repository, let backup = local.first(where: { $0.id == dayId }) else { return }
        do {
            try await repository.delete(id: backup.id)
            local.removeAll { $0.id == backup.id }
            deletedSnapshotBackup = backup
            isDeleted = true
            isEditingCheckIn = false
            updateSnapshots()
        } catch {
            bannerMessage = "Could not delete the check-in."
        }
    }

    func undoDelete() async {
        guard let repository, let backup = deletedSnapshotBackup else { return }
        do {
            try await repository.upsert(backup)
            local.removeAll { $0.id == backup.id }
            local.append(backup)
            deletedSnapshotBackup = nil
            isDeleted = false
            updateSnapshots()
        } catch {
            bannerMessage = "Could not restore the check-in."
        }
    }

    func fillEditor(from snapshot: DailyHealthSnapshot?) {
        if let mood = snapshot?.mood {
            manualMood = mood.moodScore
            manualEnergy = mood.energyScore
            manualStress = mood.stressScore
        }
        if let nutrition = snapshot?.nutrition, nutrition.source == .manualEntry {
            savesNutrition = true
            manualCalories = nutrition.caloriesKcal
            manualProtein = nutrition.proteinGrams
            manualCarbs = nutrition.carbsGrams
            manualFat = nutrition.fatGrams
        }
    }
}
