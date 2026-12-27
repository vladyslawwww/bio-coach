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
            Text(progressText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(BioColor.readiness)
                .accessibilityIdentifier(AccessibilityID.intakeProgress)
            Text(question.prompt)
                .font(.title3.bold())
                .accessibilityIdentifier(AccessibilityID.intakeQuestion)
            quickChoiceChips
            answerField
            Button(isEditing ? "Save answer" : "Save and continue", action: onSave)
                .disabled(answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .buttonStyle(.borderedProminent)
                .tint(BioColor.readiness)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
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
                            : BioColor.slateMist.opacity(0.24)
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

    private var quickChoiceChips: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 120), spacing: BioSpacing.xs)],
            spacing: BioSpacing.xs
        ) {
            ForEach(question.quickChoices, id: \.self) { choice in
                let isSelected = answerText == choice
                Button {
                    answerText = choice
                } label: {
                    Text(choice)
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .padding(.horizontal, BioSpacing.xs)
                        .padding(.vertical, 6)
                        .foregroundStyle(isSelected ? BioColor.readiness : .primary)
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
                TextField("Your answer", text: $answerText, axis: .vertical)
                    .lineLimit(3 ... 6)
                    .accessibilityIdentifier(AccessibilityID.intakeEditAnswerField)
            } else {
                TextField("Your answer", text: $answerText, axis: .vertical)
                    .lineLimit(3 ... 6)
                    .accessibilityIdentifier(AccessibilityID.intakeAnswerField)
            }
        }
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
