import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct LongTermGoalStrategySection: View {
    @ObservedObject var controller: CoachingTrialController
    let snapshots: [DailyHealthSnapshot]
    let plans: [PlannedActivityBlock]
    let strengthScore: Int

    @State private var goalName = ""
    @State private var desiredPhase: GoalPhase = .maintenance
    @State private var activePhase: GoalPhase = .maintenance
    @State private var activeTarget = ""
    @State private var targetUnit = ""
    @State private var lowerBound = ""
    @State private var upperBound = ""
    @State private var targetStep = ""
    @State private var review: PlateauGoalReview?
    @State private var isEditingGoal = false

    private var strengthValues: [Double] {
        let samples = snapshots.flatMap(\.workouts).flatMap { session in
            Dictionary(grouping: session.sets, by: {
                $0.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }).compactMap { exercise, sets -> (String, Double)? in
                let estimate = sets.map(\.estimatedOneRepMaxKg).filter { $0.isFinite && $0 > 0 }.max()
                return estimate.map { (exercise, $0) }
            }
        }
        let grouped = Dictionary(grouping: samples, by: \.0)
        guard let exercise = grouped.keys.sorted().max(by: {
            (grouped[$0]?.count ?? 0) < (grouped[$1]?.count ?? 0)
        }) else { return [] }
        return (grouped[exercise] ?? []).map(\.1)
    }

    private var historyRevision: String {
        let snapshotRevision = snapshots.sorted { $0.id < $1.id }.map { snapshot in
            let values = snapshot.workouts.flatMap(\.sets)
                .map { "\($0.exerciseName):\($0.estimatedOneRepMaxKg)" }
                .sorted()
                .joined(separator: ",")
            return "\(snapshot.id)[\(values)]"
        }
        .joined(separator: "|")
        let planRevision = plans.sorted { $0.id.uuidString < $1.id.uuidString }.map { plan in
            "\(plan.id.uuidString):\(plan.activityKind.rawValue):"
                + "\(plan.startDate.timeIntervalSince1970):\(plan.endDate.timeIntervalSince1970)"
        }.joined(separator: "|")
        let goal = controller.goalConfiguration.map {
            "\($0.goalName):\($0.desiredPhase.rawValue):\($0.activePhase.rawValue):"
                + "\($0.activeTarget):\($0.targetBounds.lower):\($0.targetBounds.upper):\($0.targetStep)"
        } ?? "unconfigured"
        return "\(snapshotRevision)#\(planRevision)#\(goal)"
    }

    private var evidence: PlateauGoalEvidence {
        PlateauGoalEvidence(
            strengthValues: strengthValues,
            completedSessions: adherence.completed,
            plannedSessions: adherence.planned,
            currentStrengthScore: strengthScore,
            historyRevision: historyRevision
        )
    }

    private var adherence: PlanAdherence.Count {
        let end = snapshots.map(\.day).max()?.addingTimeInterval(86400)
            ?? plans.map(\.endDate).max()
            ?? .distantPast
        return PlanAdherence.evaluate(
            plans: plans,
            workouts: snapshots.flatMap(\.workouts),
            through: end,
            calendar: .current
        ).total
    }

    var body: some View {
        Section("Long-term goal") {
            if controller.goalConfiguration == nil {
                goalForm
            } else {
                if let configuration = controller.goalConfiguration {
                    Text("\(configuration.goalName) · active \(configuration.activePhase.rawValue)")
                    Text(
                        "Current target: \(configuration.activeTarget.formatted()) "
                            + "\(configuration.targetUnit). Forward planning does not change it."
                    )
                    .foregroundStyle(.secondary)
                }
                if let review {
                    Text(review.explanation)
                    if let proposal = review.proposal {
                        Text(proposal.evidence)
                            .font(.footnote)
                        Text(proposal.uncertainty)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text(
                            "Proposed: \(proposal.phase.rawValue), target "
                                + "\(proposal.target.formatted()) \(proposal.targetUnit)"
                        )
                        .font(.headline)
                        ForEach(proposal.milestones, id: \.month) { milestone in
                            LabeledContent("Month \(milestone.month)", value: milestone.description)
                        }
                        Button("Approve goal change") {
                            Task {
                                await controller.approveGoalProposal(
                                    proposalID: proposal.id,
                                    currentRevision: historyRevision
                                )
                            }
                        }
                        .accessibilityIdentifier(AccessibilityID.approveGoalChangeButton)
                    }
                }
                Button("Edit goal and bounds") {
                    loadConfigurationDraft()
                    isEditingGoal = true
                }
                .accessibilityIdentifier(AccessibilityID.editGoalConfigurationButton)
                .sheet(isPresented: $isEditingGoal) {
                    configurationEditor
                }
            }
            if let message = controller.message {
                Text(message).foregroundStyle(.secondary)
            }
        }
        .task(id: historyRevision) {
            await controller.load()
            review = await controller.proposeGoalReview(evidence: evidence)
        }
        .onChange(of: controller.goalConfiguration) { _, _ in
            Task {
                review = await controller.proposeGoalReview(evidence: evidence)
            }
        }
    }

    @ViewBuilder
    private var goalForm: some View {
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

    private var configurationEditor: some View {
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

    private func loadConfigurationDraft() {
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

    private func clearConfigurationDraft() {
        goalName = ""
        lowerBound = ""
    }
}
