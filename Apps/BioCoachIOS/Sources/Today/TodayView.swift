import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

/// Focused default tab eliminating decision fatigue: blunt time-of-day routine CTAs,
/// emphasized zero-shame streaks & weekly goals, and an interactive 5-pillar calendar.
struct TodayView: View {
    @Bindable var health: HealthStore
    @Bindable var wellness: WellnessRoutineStore
    @Bindable var measurements: MeasurementCheckInStore
    @Bindable var dailyRoutine: DailyRoutineStore
    let trainingStore: TrainingSessionStore
    let goals: ProgressGoalStore
    let milestones: ProgressMilestones
    let onOpenTrain: () -> Void
    let onOpenAnalytics: (AnalyticsLens) -> Void
    let onOpenMilestones: () -> Void
    let onOpenSetup: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(RoutineNotificationScheduler.routeKey) private var reminderRoute = ""
    @State private var selectedSlot: RoutineSlot = .morning
    @State var showScheduleSheet = false
    @State var showBodySheet = false
    @State var showHydrationSheet = false
    @State var showSupplementsSheet = false
    @State var showCaffeineSheet = false
    @State var showMoodSheet = false
    @State var feedbackNotice: String?

    var analyticsInput: HistoricalAnalytics3DEngine.Input {
        HistoricalAnalytics3DEngine.Input(
            workouts: trainingStore.state.history,
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot,
            measurements: measurements.snapshot,
            referenceDate: health.now(),
            calendar: health.calendar
        )
    }

    var evaluation: DailyRoutineEvaluation {
        DailyRoutineEvaluator.evaluate(archive: dailyRoutine.archive, input: analyticsInput)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: BioSpacing.md) {
                    banners
                    TodayRoutineFocusCard(
                        evaluation: evaluation,
                        selectedSlot: $selectedSlot,
                        canUndo: dailyRoutine.canUndo,
                        onPrimaryAction: handlePrimaryAction,
                        onMarkDone: handleMarkDone,
                        onSkip: handleSkip,
                        onResetItem: handleResetItem,
                        onUndo: handleUndo,
                        onEditSchedule: { showScheduleSheet = true }
                    )
                    TodayStreakGoalCard(
                        milestones: milestones,
                        goals: goals.current,
                        thresholds: dailyRoutine.archive.config.pillarThresholds,
                        onOpenMilestones: onOpenMilestones
                    )
                    PillarGoalCalendarCard(
                        input: analyticsInput,
                        thresholds: dailyRoutine.archive.config.pillarThresholds,
                        calendar: health.calendar,
                        referenceDate: health.now()
                    )
                }
                .padding(BioSpacing.md)
                .padding(.bottom, 40)
            }
            .bioCanvasBackground()
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarButtons }
            .task {
                await dailyRoutine.refresh()
                selectedSlot = RoutineSlot(rawValue: reminderRoute) ?? evaluation.activeSlot
            }
            .onChange(of: reminderRoute, initial: true) { _, route in
                if route == "measurements" {
                    showBodySheet = true
                } else if route == "check-in" {
                    showMoodSheet = true
                } else if let slot = RoutineSlot(rawValue: route) {
                    selectedSlot = slot
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    selectedSlot = RoutineSlot(rawValue: reminderRoute) ?? evaluation.activeSlot
                }
            }
            .onChange(of: dailyRoutine.archive.config) { _, _ in
                selectedSlot = evaluation.activeSlot
            }
            .sheet(isPresented: $showScheduleSheet) { RoutineScheduleSheet(dailyRoutine: dailyRoutine) }
            .sheet(isPresented: $showBodySheet) {
                BodyMetricsSheet(measurements: measurements, health: health, goals: goals) {
                    feedbackNotice = $0
                }
            }
            .sheet(isPresented: $showHydrationSheet) { HydrationSheet(wellness: wellness) }
            .sheet(isPresented: $showSupplementsSheet) { SupplementStackSheet(wellness: wellness) }
            .sheet(isPresented: $showCaffeineSheet) { CaffeineSheet(wellness: wellness) }
            .sheet(isPresented: $showMoodSheet) {
                TodayQuickMoodSheet(health: health) { feedbackNotice = $0 }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarButtons: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { onOpenAnalytics(.recovery) } label: { Image(systemName: "cube.transparent") }
                .accessibilityLabel("Open 3D Analytics")
                .accessibilityIdentifier(AccessibilityID.todayAnalyticsButton)
            Button("Setup & Reassessment", systemImage: "list.bullet.clipboard", action: onOpenSetup)
            Button(action: onOpenMilestones) { Image(systemName: "trophy") }
                .accessibilityLabel("Progress and Awards")
                .accessibilityIdentifier(AccessibilityID.todayMilestonesButton)
        }
    }

    @ViewBuilder
    private var banners: some View {
        if let banner = health.bannerMessage {
            BioStatusBanner(message: banner, systemImage: "info.circle", accent: BioColor.longevity)
                .accessibilityIdentifier(AccessibilityID.todayStatusBanner)
        }
        if let feedbackNotice {
            BioStatusBanner(
                message: feedbackNotice,
                systemImage: "checkmark.circle.fill",
                accent: BioColor.longevity
            )
        }
    }
}
