import BioCoachDomain
import SwiftUI

struct HealthCheckInSummaryView: View {
    let record: DailyHealthSnapshot

    var body: some View {
        VStack(spacing: 4) {
            if let mood = record.mood {
                Text("Mood \(mood.moodScore)/5 • Energy \(mood.energyScore)/5 • Stress \(mood.stressScore)/5")
                    .font(.subheadline)
            }
            if let nutrition = record.nutrition, nutrition.source == .manualEntry {
                let protein = Int(nutrition.proteinGrams.rounded())
                let carbs = Int(nutrition.carbsGrams.rounded())
                let fat = Int(nutrition.fatGrams.rounded())
                let macros = "\(protein)g P • \(carbs)g C • \(fat)g F"
                Text("Manual: \(nutrition.caloriesKcal) kcal • \(macros)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
