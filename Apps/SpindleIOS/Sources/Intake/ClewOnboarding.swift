import SpindleAnalytics
import SpindlePersistence
import SwiftUI

struct ClewOnboarding: ViewModifier {
    let store: IntakeDraftStore
    let health: HealthStore
    let wellness: WellnessRoutineStore
    let goals: GoalStore
    let routine: DailyRoutineStore
    let input: () -> HistoricalAnalytics3DEngine.Input
    let clew: ClewHarnessStore
    let voice: VoiceInputStore
    let shouldStartAutomatically: Bool
    let onDeepDive: () -> Void
    @Binding var showsSetup: Bool
    @AppStorage("spindle.clew.intakePresented") private var intakePresented = false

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
                    ClewSetupView(
                        health: health,
                        wellness: wellness,
                        goals: goals,
                        routine: routine,
                        input: input,
                        clew: clew,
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
