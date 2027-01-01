import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// Deep Historical Analytics Studio with interactive SceneKit 3D Terrain/Cloud + Swift Charts 2D.
struct AnalyticsExplorerView: View {
    @ObservedObject var trainingStore: TrainingSessionStore
    @Bindable var health: HealthStore
    @Bindable var wellness: WellnessRoutineStore
    @Bindable var measurements: MeasurementCheckInStore
    let cardio: CardioStore
    let goal: BodyGoal?
    let onAskClew: ((String) -> Void)?

    @Environment(\.dismiss) var dismiss
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.spindleSensorySafe) var sensorySafe

    @State var selectedLens: AnalyticsLens
    @State var selectedMuscle: MuscleGroup?
    @State var selectedRange: AnalyticsTimeRange = .month
    @State var visualMode: Chart3DVisualMode = .chart2D
    @State var isolatedRow: Int?
    @State var inspected: Chart3DInspectedPoint?
    @State var resetToken = 0

    init(
        initialLens: AnalyticsLens = .training,
        trainingStore: TrainingSessionStore,
        health: HealthStore,
        wellness: WellnessRoutineStore,
        measurements: MeasurementCheckInStore,
        cardio: CardioStore,
        goal: BodyGoal?,
        onAskClew: ((String) -> Void)? = nil
    ) {
        _selectedLens = State(initialValue: initialLens)
        self.trainingStore = trainingStore
        self.health = health
        self.wellness = wellness
        self.measurements = measurements
        self.cardio = cardio
        self.goal = goal
        self.onAskClew = onAskClew
    }

    var report: HistoricalAnalyticsLensReport {
        HistoricalAnalytics3DEngine.buildReport(
            lens: selectedLens,
            range: selectedRange,
            input: analyticsInput
        )
    }

    var analyticsInput: HistoricalAnalytics3DEngine.Input {
        HistoricalAnalytics3DEngine.Input(
            workouts: trainingStore.state.history,
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot,
            measurements: measurements.snapshot,
            cardio: cardio.sessions,
            referenceDate: selectedLens == .training ? Date() : health.now(),
            calendar: health.calendar,
            trainingMuscle: selectedMuscle
        )
    }

    var lensAccent: Color {
        switch selectedLens {
        case .training: SpindlePalette.strength
        case .recovery: SpindlePalette.sleep
        case .nutrition: SpindlePalette.food
        case .body: SpindlePalette.food
        }
    }

    var availableModes: [Chart3DVisualMode] {
        report.scatterPoints.isEmpty ? [.terrain, .chart2D] : [.terrain, .cloud, .chart2D]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: SpindleSpacing.md) {
                    if dynamicTypeSize.isAccessibilitySize {
                        accessibleFilters
                    } else {
                        lensPicker
                    }
                    if !dynamicTypeSize.isAccessibilitySize {
                        rangeAndModeRow
                    }
                    stageCard
                    kpiStrip
                    if selectedLens == .training || selectedLens == .body {
                        AnatomyCard(
                            input: analyticsInput,
                            goal: goal,
                            range: selectedRange,
                            selection: $selectedMuscle
                        )
                    }
                    insightFooter
                }
                .padding(SpindleSpacing.md)
            }
            .spindleCanvasBackground()
            .navigationTitle("Analytics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.analyticsDoneButton)
                }
            }
            .onChange(of: report) { _, updated in
                inspected = nil
                isolatedRow = nil
                if updated.scatterPoints.isEmpty, visualMode == .cloud {
                    visualMode = .terrain
                }
            }
            .onChange(of: visualMode) { _, _ in inspected = nil; isolatedRow = nil }
        }
    }
}
