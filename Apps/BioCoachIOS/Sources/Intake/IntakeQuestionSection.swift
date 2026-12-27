import BioCoachPersistence
import SwiftUI

struct IntakeQuestionSection: View {
    let question: IntakeQuestion
    let isEditing: Bool
    let saveFailed: Bool
    @Binding var answerText: String
    let onSave: () -> Void

    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var questionIndex: Int {
        IntakeQuestion.allCases.firstIndex(of: question) ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.md) {
            progressRail
            Text(progressText.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(BioColor.readiness)
                .accessibilityIdentifier(AccessibilityID.intakeProgress)
            Text(question.prompt)
                .font(.title3.bold())
                .accessibilityIdentifier(AccessibilityID.intakeQuestion)
            quickChoiceList
            answerField
            Button(action: onSave) {
                Label(
                    isEditing ? "Save answer" : "Save and continue",
                    systemImage: "arrow.right"
                )
            }
            .disabled(answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.readiness))
            .accessibilityIdentifier(AccessibilityID.intakeSaveAnswer)
            if saveFailed {
                Text("Your answer could not be saved. Please try again.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text("Saved on this device. You can pause and return whenever you want.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(BioSpacing.lg)
        .bioCardChrome(radius: BioRadius.hero, tint: BioColor.readiness)
    }

    private var progressRail: some View {
        HStack(spacing: 4) {
            ForEach(Array(IntakeQuestion.allCases.enumerated()), id: \.offset) { idx, _ in
                Capsule()
                    .fill(
                        idx <= questionIndex
                            ? BioColor.readiness
                            : BioColor.slateMist.opacity(0.20)
                    )
                    .frame(height: 5)
            }
        }
        .animation(
            BioMotion.calm(sensorySafe: sensorySafe, reduceMotion: reduceMotion),
            value: questionIndex
        )
        .accessibilityHidden(true)
    }

    private var quickChoiceList: some View {
        VStack(spacing: BioSpacing.xs) {
            ForEach(question.quickChoices, id: \.self) { choice in
                let isSelected = answerText == choice
                Button {
                    let animation = BioMotion.snappy(
                        sensorySafe: sensorySafe,
                        reduceMotion: reduceMotion
                    )
                    withAnimation(animation) {
                        answerText = choice
                    }
                } label: {
                    HStack(spacing: BioSpacing.sm) {
                        Text(choice)
                            .font(.subheadline.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? BioColor.readiness : .primary)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.body)
                            .foregroundStyle(isSelected ? BioColor.readiness : BioColor.slateMist)
                    }
                    .padding(.horizontal, BioSpacing.md)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .bioCardChrome(
                        radius: BioRadius.chip,
                        tint: isSelected ? BioColor.readiness : nil,
                        sunken: !isSelected
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var answerField: some View {
        Group {
            if isEditing {
                TextField("Or write your own answer...", text: $answerText, axis: .vertical)
                    .lineLimit(2 ... 5)
                    .accessibilityIdentifier(AccessibilityID.intakeEditAnswerField)
            } else {
                TextField("Or write your own answer...", text: $answerText, axis: .vertical)
                    .lineLimit(2 ... 5)
                    .accessibilityIdentifier(AccessibilityID.intakeAnswerField)
            }
        }
        .font(.subheadline)
        .padding(BioSpacing.sm)
        .bioCardChrome(radius: BioRadius.chip, sunken: true)
    }

    private var progressText: String {
        "Question \(questionIndex + 1) of \(IntakeQuestion.allCases.count)"
    }
}

private extension IntakeQuestion {
    var quickChoices: [String] {
        switch self {
        case .goals:
            ["Build muscle & strength", "Body recomposition", "Energy & consistency"]
        case .schedule:
            ["3 days · 45 min", "4 days · 60 min", "Short 20-min sessions"]
        case .equipment:
            ["Commercial gym", "Dumbbells at home", "Bodyweight only"]
        case .constraints:
            ["Busy workdays", "Protect lower back", "No major limits"]
        case .currentTraining:
            ["Starting fresh", "1-2 sessions/week", "3+ sessions/week"]
        case .eatingHabits:
            ["Track in Fitatu", "High protein focus", "Keep it simple"]
        case .sleep:
            ["7-8 hours steady", "Often under 6.5h", "Late bedtimes"]
        case .supplements:
            ["Creatine & vitamin D", "Protein powder", "None right now"]
        case .recurringObstacles:
            ["Low energy after work", "Missed days derail me", "Schedule changes"]
        }
    }
}
