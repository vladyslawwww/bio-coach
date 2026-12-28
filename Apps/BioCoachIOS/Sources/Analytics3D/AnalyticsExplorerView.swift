import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

/// Deep Historical Analytics Studio with interactive SceneKit 3D Terrain/Cloud + Swift Charts 2D.
struct AnalyticsExplorerView: View {
    @ObservedObject var trainingStore: TrainingSessionStore
    @Bindable var health: HealthStore
    @Bindable var wellness: WellnessRoutineStore
    @Bindable var measurements: MeasurementCheckInStore
    let onAskCoach: ((String) -> Void)?

    @Environment(\.dismiss) var dismiss
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.bioSensorySafe) var sensorySafe

    @State var selectedLens: AnalyticsLens
    @State var selectedRange: AnalyticsTimeRange = .month
    @State var visualMode: Bio3DVisualMode = .terrain
    @State var inspected: Bio3DInspectedPoint?
    @State var resetToken = 0

    init(
        initialLens: AnalyticsLens = .training,
        trainingStore: TrainingSessionStore,
        health: HealthStore,
        wellness: WellnessRoutineStore,
        measurements: MeasurementCheckInStore,
        onAskCoach: ((String) -> Void)? = nil
    ) {
        _selectedLens = State(initialValue: initialLens)
        self.trainingStore = trainingStore
        self.health = health
        self.wellness = wellness
        self.measurements = measurements
        self.onAskCoach = onAskCoach
    }

    var report: HistoricalAnalyticsLensReport {
        HistoricalAnalytics3DEngine.buildReport(
            lens: selectedLens,
            range: selectedRange,
            input: HistoricalAnalytics3DEngine.Input(
                workouts: trainingStore.state.history,
                healthSnapshots: health.snapshots,
                wellnessSnapshot: wellness.snapshot,
                measurements: measurements.snapshot,
                referenceDate: Date()
            )
        )
    }

    var lensAccent: Color {
        switch selectedLens {
        case .training: BioColor.strength
        case .recovery: BioColor.readiness
        case .nutrition: BioColor.longevity
        case .body: BioColor.physique
        }
    }

    private var availableModes: [Bio3DVisualMode] {
        report.scatterPoints.isEmpty ? [.terrain, .chart2D] : [.terrain, .cloud, .chart2D]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: BioSpacing.md) {
                    lensPicker
                    rangeAndModeRow
                    stageCard
                    kpiStrip
                    if visualMode != .chart2D {
                        detailChart2DCard
                    }
                    insightFooter
                }
                .padding(BioSpacing.md)
            }
            .bioCanvasBackground()
            .navigationTitle("3D Analytics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.analyticsDoneButton)
                }
            }
            .onChange(of: report) { _, updated in
                inspected = nil
                if updated.scatterPoints.isEmpty, visualMode == .cloud {
                    visualMode = .terrain
                }
            }
            .onChange(of: visualMode) { _, _ in inspected = nil }
        }
    }

    private var lensPicker: some View {
        HStack(spacing: 6) {
            ForEach(AnalyticsLens.allCases) { lens in
                let isSelected = selectedLens == lens
                Button { selectedLens = lens } label: {
                    HStack(spacing: 5) {
                        Image(systemName: lens.systemImage).font(.caption2.weight(.bold))
                        Text(lens.title).font(.caption.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(isSelected ? lensAccent : BioColor.surfaceCard, in: Capsule())
                    .foregroundStyle(isSelected ? selectedPillTextColor : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var rangeAndModeRow: some View {
        HStack(spacing: BioSpacing.sm) {
            HStack(spacing: 4) {
                ForEach(AnalyticsTimeRange.allCases) { range in
                    let active = selectedRange == range
                    Button(range.shortLabel) { selectedRange = range }
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(active ? lensAccent.opacity(0.22) : Color.clear, in: Capsule())
                        .foregroundStyle(active ? lensAccent : .secondary)
                        .buttonStyle(.plain)
                }
            }
            Spacer()
            Picker("Mode", selection: $visualMode) {
                ForEach(availableModes) { mode in Text(mode.rawValue).tag(mode) }
            }
            .pickerStyle(.menu)
            .tint(lensAccent)
        }
    }

    private var selectedPillTextColor: Color {
        colorScheme == .dark ? BioColor.canvasPrimary : .white
    }
}
