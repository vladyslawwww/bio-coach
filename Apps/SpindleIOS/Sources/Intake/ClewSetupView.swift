import SpindleDomain
import SpindlePersistence
import SwiftUI

struct ClewSetupView: View {
    private enum Step: Int, CaseIterable {
        case goals, schedule, health, clew

        var title: String {
            switch self {
            case .goals: "Goals and profile"
            case .schedule: "Schedule"
            case .health: "Health data and habits"
            case .clew: "Clew"
            }
        }
    }

    @AppStorage("spindle.onboarding.step") private var savedStep = Step.goals.rawValue
    @AppStorage("spindle.onboarding.finished") private var finished = false
    let health: HealthStore
    let wellness: WellnessRoutineStore
    let goals: ProgressGoalStore
    let routine: DailyRoutineStore
    @ObservedObject var clew: ClewHarnessStore
    let voice: VoiceInputStore
    let onDeepDive: () -> Void
    let onClose: () -> Void
    @State private var showsSurvey = false
    @State private var status: String?
    @State private var showsRoutine = false
    @State private var showsSupplements = false
    @State private var showsHydration = false
    @State private var showsReassessment = false
    @State private var showsClewSettings = false

    var body: some View {
        NavigationStack {
            SpindleForm {
                Picker("Setup step", selection: $savedStep) {
                    ForEach(Step.allCases, id: \.rawValue) { step in
                        Text(step.title).tag(step.rawValue)
                    }
                }
                currentStep
                Button(step == .clew ? "Finish Setup" : "Next") { advance() }
            }
            .navigationTitle("Spindle setup")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: onClose) } }
            .sheet(isPresented: $showsSurvey) { ClewIntakeView(store: .local) { showsSurvey = false } }
            .sheet(isPresented: $showsRoutine) { RoutineScheduleSheet(dailyRoutine: routine) }
            .sheet(isPresented: $showsSupplements) { SupplementStackSheet(wellness: wellness) }
            .sheet(isPresented: $showsHydration) { HydrationSheet(wellness: wellness) }
            .sheet(isPresented: $showsReassessment) {
                ClewReassessmentView(
                    goals: goals, routine: routine, onDeepDive: clew.hasAPIKey ? onDeepDive : nil
                )
            }
            .sheet(isPresented: $showsClewSettings) { ClewSettingsSheet(store: clew, voice: voice) }
        }
    }

    private var step: Step {
        Step(rawValue: savedStep) ?? .goals
    }

    private var currentStep: some View {
        Section(step.title) {
            switch step {
            case .goals:
                Button("Clew survey") { showsSurvey = true }
                Button("Training and weight goals") { showsReassessment = true }
                NavigationLink("Daily nutrition goals") { NutritionGoalsView(health: health) }
            case .schedule:
                Button("Routine windows and measurement cadence") { showsRoutine = true }
                Button("Reassess goals and approach") { showsReassessment = true }
            case .health:
                Button("Connect Apple Health") { Task { await connectHealth() } }
                if let status {
                    Text(status).foregroundStyle(SpindlePalette.inkMuted)
                }
                Button("Set up hydration") { showsHydration = true }
                Button("Set up supplement stack") { showsSupplements = true }
            case .clew:
                if clew.hasAPIKey {
                    Button("Deep-dive with Clew", action: onDeepDive)
                    Button("AI settings") { showsClewSettings = true }
                } else {
                    Text("Ask Clew to explain, plan or change anything here. It uses your own AI key.")
                    Button("Add an AI key (optional)") { showsClewSettings = true }
                    Text("Everything else works without a key.").foregroundStyle(SpindlePalette.inkMuted)
                }
                if finished {
                    Button("Restart setup") {
                        finished = false
                        savedStep = Step.goals.rawValue
                    }
                }
            }
        }
    }

    private func advance() {
        if let next = Step(rawValue: savedStep + 1) {
            savedStep = next.rawValue
        } else {
            finished = true
            onClose()
        }
    }

    private func connectHealth() async {
        do {
            try await health.reconnect(.appleHealth)
            status = "Apple Health synced."
        } catch { status = "Apple Health sync unavailable." }
    }
}
