import BioCoachDomain
import SwiftUI

extension FitNotesAddExerciseSheet {
    var muscleFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                musclePill(title: "All", muscle: nil)
                ForEach(MuscleGroup.allCases) { muscle in
                    musclePill(title: muscle.displayName, muscle: muscle)
                }
            }
            .padding(.horizontal, BioSpacing.md)
            .padding(.vertical, BioSpacing.xs)
        }
    }

    private func musclePill(title: String, muscle: MuscleGroup?) -> some View {
        let active = selectedMuscle == muscle
        let activeText: Color = colorScheme == .dark ? BioColor.canvasPrimary : .white
        return Button {
            selectedMuscle = muscle
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(active ? BioColor.strength : BioColor.surfaceCard, in: Capsule())
                .foregroundStyle(active ? activeText : Color.primary)
        }
        .buttonStyle(.plain)
    }
}
