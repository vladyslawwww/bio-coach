import BioCoachPersistence
import SwiftUI

struct CoachOnboarding: ViewModifier {
    let store: IntakeDraftStore
    let health: HealthStore
    let wellness: WellnessRoutineStore
    let goals: ProgressGoalStore
    let routine: DailyRoutineStore
    let coach: CoachHarnessStore
    let voice: VoiceInputStore
    let shouldStartAutomatically: Bool
    let onDeepDive: () -> Void
    @Binding var showsSetup: Bool
    @AppStorage("biocoach.coach.intakePresented") private var intakePresented = false

    func body(content: Content) -> some View {
        content
            .task {
                guard shouldStartAutomatically, !intakePresented else { return }
                do {
                    let draft = try await store.load(profileID: "primary")
                    if draft.hasContinued {
                        intakePresented = true
                    } else {
                        showsSetup = true
                    }
                } catch {
                    showsSetup = true
                }
            }
            .sheet(
                isPresented: $showsSetup,
                onDismiss: { intakePresented = true },
                content: {
                    CoachSetupView(
                        health: health,
                        wellness: wellness,
                        goals: goals,
                        routine: routine,
                        coach: coach,
                        voice: voice,
                        onDeepDive: {
                            showsSetup = false
                            onDeepDive()
                        },
                        onClose: { showsSetup = false }
                    )
                }
            )
    }
}
