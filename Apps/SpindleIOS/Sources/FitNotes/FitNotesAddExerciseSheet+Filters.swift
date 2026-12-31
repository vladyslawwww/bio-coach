import SpindleDomain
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
            .padding(.horizontal, SpindleSpacing.md)
            .padding(.vertical, SpindleSpacing.xs)
        }
    }

    private func musclePill(title: String, muscle: MuscleGroup?) -> some View {
        let active = selectedMuscle == muscle
        let activeText: Color = colorScheme == .dark ? SpindlePalette.canvasPrimary : .white
        return Button {
            selectedMuscle = muscle
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(active ? SpindlePalette.ink : SpindlePalette.surfaceCard, in: Capsule())
                .foregroundStyle(active ? activeText : Color.primary)
        }
        .buttonStyle(.plain)
    }
}
