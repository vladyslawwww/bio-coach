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
                food
                pillarRows
            }
            .foregroundStyle(SpindlePalette.ink)
            .padding(.horizontal, SpindleSpacing.lg)
            .padding(.vertical, SpindleSpacing.md)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
        .spindleCanvasBackground()
        .navigationTitle("Goals")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: goals.settings) { restart() }
        .onChange(of: plan) { restart() }
    }

    private func restart() {
        draft = GoalDraft(saved: goals.settings, body: plan, now: now)
    }

    // MARK: - Food

    private var food: some View {
        GoalRow(pillar: .food, value: foodValue, advice: foodAdvice) {
            NavigationLink("Edit") { NutritionGoalsView(health: health) }
                .buttonStyle(SpindleSecondaryButtonStyle())
                .accessibilityLabel("Edit food goals")
        } more: {
            if let corrected = draft.correctedFood {
                Button("Use \(corrected.caloriesKcal.formatted()) kcal") { draft.useCorrectedFood() }
                    .buttonStyle(SpindleSecondaryButtonStyle())
            }
        }
    }

    private var foodValue: String {
        guard let food = draft.food else { return "No goal yet" }
        return "\(food.caloriesKcal.formatted()) kcal and \(Int(food.proteinGrams)) g protein a day"
    }

    private var foodAdvice: String {
        if let corrected = draft.correctedFood {
            return "Your last four weeks of weight and food point to "
                + "\(corrected.caloriesKcal.formatted()) kcal now."
        }
        guard draft.result != nil else { return "Choose a result above, or set it by hand." }
        return plan?.measuredKcal == nil
            ? "A first guess from your weight. After four weeks of weigh-ins and food logs, "
            + "it follows what your body really uses."
            : "Worked out from the result above and what your body really used in the last four weeks."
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
        stepper(.sleep, "\(hours(draft.sleepHours)) a night") {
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

    private func hours(_ value: Double) -> String {
        value.rounded() == value ? "\(Int(value)) h" : "\(Int(value)) h 30 min"
    }

    // MARK: - Save

    @ViewBuilder
    private var saveBar: some View {
        if draft.isChanged || goals.status != nil {
            VStack(spacing: SpindleSpacing.sm) {
                if let status = goals.status, !draft.isChanged || goals.previous == nil {
                    HStack {
                        Text(status).font(.subheadline)
                        if goals.previous != nil {
                            Button("Undo") { Task { _ = await goals.undo() } }
                                .buttonStyle(SpindleTextButtonStyle())
                                .font(.body.weight(.semibold))
                                .accessibilityIdentifier(AccessibilityID.goalUndo)
                        }
                    }
                }
                if draft.isChanged {
                    Button("Save goals", action: save)
                        .buttonStyle(SpindlePrimaryButtonStyle())
                        .accessibilityIdentifier(AccessibilityID.goalSave)
                }
            }
            .foregroundStyle(SpindlePalette.ink)
            .frame(maxWidth: 620)
            .padding(.horizontal, SpindleSpacing.lg)
            .padding(.vertical, SpindleSpacing.sm)
            .frame(maxWidth: .infinity)
            .background(SpindlePalette.canvasPrimary)
        }
    }

    private func save() {
        Task {
            do {
                if try await goals.save(draft.settings(), ifCurrent: draft.saved), let status = goals.status {
                    AccessibilityNotification.Announcement(status).post()
                }
            } catch {
                restart()
            }
        }
    }
}

/// One pillar's goal: its name, the value in its colour, a control, and how it compares.
struct GoalRow<Control: View, More: View>: View {
    let pillar: PillarKind
    let value: String
    let advice: String
    @ViewBuilder let control: Control
    @ViewBuilder let more: More
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: SpindleSpacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: SpindleSpacing.sm))
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pillar.title).font(.body.weight(.semibold))
                    Text(value).font(.headline).foregroundStyle(SpindlePillar(kind: pillar).color)
                }
                .accessibilityElement(children: .combine)
                if !typeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                control
            }
            Text(advice).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            more
        }
    }
}
