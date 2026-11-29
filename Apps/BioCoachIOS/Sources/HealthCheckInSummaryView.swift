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
                Text(NutritionDisplayFormatter.manualSummary(for: nutrition))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
