import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// The result someone wants and one goal for each pillar, each next to what they really did lately.
struct GoalsView: View {
    let goals: GoalStore
    let health: HealthStore
    /// Opens the body sheet. Nil where that sheet cannot open.
    let weighIn: (() -> Void)?
    private let plan: GoalPlan.Body?
    private let baseline: GoalBaseline
    private let now: Date
    private let calendar: Calendar
    @State private var draft: GoalDraft

    init(
        goals: GoalStore,
        health: HealthStore,
        input: HistoricalAnalytics3DEngine.Input,
        weighIn: (() -> Void)?
    ) {
        self.goals = goals
        self.health = health
        self.weighIn = weighIn
        plan = GoalPlan.Body(input: input)
        baseline = GoalBaseline(input: input)
        now = input.referenceDate
        calendar = input.calendar
        _draft = State(initialValue: GoalDraft(
            saved: goals.settings, body: GoalPlan.Body(input: input), now: input.referenceDate
        ))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                Text("One goal for each thread.")
                    .font(SpindleType.display(.largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                GoalResultCard(draft: $draft, now: now, calendar: calendar, weighIn: weighIn)
                GoalFoodRow(draft: $draft, health: health)
                pillarRows
            }
            .foregroundStyle(SpindlePalette.ink)
            .padding(.horizontal, SpindleSpacing.lg)
            .padding(.vertical, SpindleSpacing.md)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { GoalSaveBar(goals: goals, draft: draft) }
        .spindleCanvasBackground()
        .navigationTitle("Goals")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: goals.settings) { refresh() }
        .onChange(of: plan) { refresh() }
    }

    private func refresh() {
        draft.refresh(saved: goals.settings, body: plan)
    }

    // MARK: - The other four

    @ViewBuilder
    private var pillarRows: some View {
        stepper(
            .movement,
            "\(draft.steps.formatted()) steps a day",
            note: "30 minutes of cardio counts too."
        ) {
            Stepper("Steps a day", value: $draft.steps, in: 2000 ... 25000, step: 500)
        }
        stepper(.strength, "\(times(draft.workouts, "workout")) a week") {
            Stepper("Workouts a week", value: $draft.workouts, in: 1 ... 7)
        }
        stepper(.mind, "\(times(draft.checkIns, "check-in")) a week") {
            Stepper("Check-ins a week", value: $draft.checkIns, in: 1 ... 7)
        }
        stepper(.sleep, "\(SpindleDuration.text(hours: draft.sleepHours)) a night") {
            Stepper("Hours a night", value: $draft.sleepHours, in: 5 ... 10, step: 0.5)
        }
    }

    private func stepper(
        _ pillar: PillarKind, _ value: String, note: String? = nil, @ViewBuilder control: () -> some View
    ) -> some View {
        GoalRow(pillar: pillar, value: value, advice: advice(pillar, note: note)) {
            control()
                .labelsHidden()
                .accessibilityValue(value)
                .accessibilityIdentifier(AccessibilityID.goalStepper)
        } more: {
            EmptyView()
        }
    }

    private func advice(_ pillar: PillarKind, note: String?) -> String {
        do {
            let advice = try baseline.advice(for: pillar, goal: draft.pillars())
            return [advice, note].compactMap(\.self).joined(separator: " ")
        } catch {
            return note ?? ""
        }
    }

    private func times(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }
}
