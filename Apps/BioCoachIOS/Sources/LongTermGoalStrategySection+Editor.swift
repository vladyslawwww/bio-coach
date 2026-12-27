import BioCoachDomain
import SwiftUI

extension LongTermGoalStrategySection {
    @ViewBuilder
    var goalForm: some View {
        TextField("Agreed goal", text: $goalName)
            .accessibilityIdentifier(AccessibilityID.goalNameField)
        Picker("Goal phase", selection: $desiredPhase) {
            Text("Muscle gain").tag(GoalPhase.muscleGain)
            Text("Maintenance").tag(GoalPhase.maintenance)
            Text("Fat loss").tag(GoalPhase.fatLoss)
        }
        .accessibilityIdentifier(AccessibilityID.goalDesiredPhase)
        Picker("Current phase", selection: $activePhase) {
            Text("Muscle gain").tag(GoalPhase.muscleGain)
            Text("Maintenance").tag(GoalPhase.maintenance)
            Text("Fat loss").tag(GoalPhase.fatLoss)
        }
        .accessibilityIdentifier(AccessibilityID.goalActivePhase)
        TextField("Current target", text: $activeTarget)
            .keyboardType(.decimalPad)
            .accessibilityIdentifier(AccessibilityID.goalActiveTarget)
        TextField("Target unit", text: $targetUnit)
            .accessibilityIdentifier(AccessibilityID.goalTargetUnit)
        TextField("Lower target bound", text: $lowerBound)
            .keyboardType(.decimalPad)
            .accessibilityIdentifier(AccessibilityID.goalLowerBound)
        TextField("Upper target bound", text: $upperBound)
            .keyboardType(.decimalPad)
            .accessibilityIdentifier(AccessibilityID.goalUpperBound)
        TextField("Target adjustment step", text: $targetStep)
            .keyboardType(.decimalPad)
            .accessibilityIdentifier(AccessibilityID.goalTargetStep)
        Button("Save goal") {
            guard
                let activeTarget = Double(activeTarget),
                let lowerBound = Double(lowerBound),
                let upperBound = Double(upperBound),
                let targetStep = Double(targetStep),
                lowerBound <= upperBound,
                activeTarget.isFinite,
                lowerBound.isFinite,
                upperBound.isFinite,
                targetStep.isFinite,
                targetStep >= 0,
                !goalName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                !targetUnit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return }
            let configuration = LongTermGoalConfiguration(
                goalName: goalName,
                desiredPhase: desiredPhase,
                activePhase: activePhase,
                activeTarget: activeTarget,
                targetUnit: targetUnit,
                targetBounds: GoalTargetBounds(lower: lowerBound, upper: upperBound),
                targetStep: targetStep
            )
            Task {
                await controller.saveGoalConfiguration(configuration)
            }
        }
        .accessibilityIdentifier(AccessibilityID.saveGoalConfigurationButton)
        .disabled(goalName.isEmpty || targetUnit.isEmpty)
    }

    var configurationEditor: some View {
        NavigationStack {
            Form { goalForm }
                .navigationTitle("Goal and bounds")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { isEditingGoal = false }
                            .accessibilityIdentifier(AccessibilityID.goalConfigurationDoneButton)
                    }
                }
        }
    }

    func loadConfigurationDraft() {
        guard let configuration = controller.goalConfiguration else { return }
        goalName = configuration.goalName
        desiredPhase = configuration.desiredPhase
        activePhase = configuration.activePhase
        activeTarget = String(configuration.activeTarget)
        targetUnit = configuration.targetUnit
        lowerBound = String(configuration.targetBounds.lower)
        upperBound = String(configuration.targetBounds.upper)
        targetStep = String(configuration.targetStep)
    }

    func clearConfigurationDraft() {
        goalName = ""
        lowerBound = ""
    }
}
