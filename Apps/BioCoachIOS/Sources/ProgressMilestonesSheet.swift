import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct ProgressMilestonesSheet: View {
    let milestones: ProgressMilestones
    let goals: ProgressGoalStore
    var calendarInput: HistoricalAnalytics3DEngine.Input?
    var pillarThresholds: PillarGoalThresholds = .standard
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.bioSensorySafe) var sensorySafe
    private var reduceMotion: Bool {
        systemReduceMotion || sensorySafe
    }

    @State private var selection = "training"
    @GestureState private var tilt: CGFloat = 0
    @State private var workoutDays = 0
    @State var showPillarCalendar = false

    var body: some View {
        NavigationStack {
            List {
                if let track = milestones.tracks.first(where: { $0.id == selection }) {
                    showcase(track)
                    ProgressStreakView(track: track, workoutDaysPerWeek: goals.current.workoutDaysPerWeek)
                }
                pillarCalendarSection
                weeklyGoalSection
            }
            .navigationTitle("Progress & Awards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.accessibilityIdentifier("awards.done") }
            .sheet(isPresented: $showPillarCalendar) { pillarCalendarSheetContent }
        }
        .task {
            await goals.refresh()
            workoutDays = goals.current.workoutDaysPerWeek ?? 0
        }
    }

    private var weeklyGoalSection: some View {
        Section("This Week") {
            weeklyGoalSummary
            Picker("Weekly goal", selection: $workoutDays) {
                Text("Off").tag(0)
                ForEach(1 ... 7, id: \.self) { Text($0 == 1 ? "1 day" : "\($0) days").tag($0) }
            }
            .accessibilityIdentifier("awards.goal")
            if workoutDays != (goals.current.workoutDaysPerWeek ?? 0) {
                Button("Save Weekly Goal", action: saveWeeklyGoal).accessibilityIdentifier("awards.save")
            }
            if let status = goals.status {
                Text(status).foregroundStyle(.secondary)
            }
        }
    }

    private var weeklyGoalSummary: some View {
        let days = milestones.trainingDaysThisWeek
        return Group {
            if let target = goals.current.workoutDaysPerWeek {
                LabeledContent("Strength training", value: "\(days) / \(target) days")
                ProgressView(value: Double(min(days, target)), total: Double(target))
                    .accessibilityLabel("Training days this week")
            } else {
                LabeledContent("Strength training", value: days == 1 ? "1 day" : "\(days) days")
            }
        }
    }

    private var trackPicker: some View {
        HStack(spacing: 0) {
            ForEach(milestones.tracks) { item in
                Button { selection = item.id } label: {
                    Image(systemName: item.emblem.symbol)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(selection == item.id ? item.emblem.tint : .white.opacity(0.7))
                        .background(
                            selection == item.id ? item.emblem.tint.opacity(0.18) : .clear,
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("awards.\(item.id)")
                .accessibilityLabel(item.title)
                .accessibilityValue("\(item.count)")
                .accessibilityAddTraits(selection == item.id ? .isSelected : [])
            }
        }
    }

    private func showcase(_ track: ProgressMilestones.Track) -> some View {
        VStack(spacing: 8) {
            trackPicker
            Text(track.title.uppercased()).font(.caption.bold()).tracking(1.6)
            Text("\(track.count)").font(.largeTitle.bold().monospacedDigit())
            medalStage(track)
            Text(track.rankTitle)
                .font(.title2.bold())
            if track.earned.isEmpty {
                Text("Log your first day to earn this award")
            } else if let remaining = track.remainingDays, let next = track.next {
                Text("\(remaining) more \(remaining == 1 ? "day" : "days") to reach \(next)")
            } else {
                Text("All milestones earned")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 9), spacing: 6) {
                ForEach(ProgressMilestones.Track.thresholds, id: \.self) { threshold in
                    VStack {
                        Image(systemName: track.count >= threshold ? "seal.fill" : "circle")
                        Text(String(threshold)).font(.caption2.monospacedDigit()).lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(track.count >= threshold ? track.emblem.tint : Color.white.opacity(0.72))
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(threshold == 1 ? "1 day" : "\(threshold) days")
                    .accessibilityValue(track.count >= threshold ? "Earned" : "Locked")
                }
            }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(.vertical)
        .listRowBackground(RadialGradient(
            colors: [track.emblem.tint.opacity(0.42), .black.opacity(0.96)],
            center: .center,
            startRadius: 8,
            endRadius: 230
        ).background(.black))
        .sensoryFeedback(trigger: selection) { _, _ in sensorySafe ? nil : .selection }
    }

    private func medalStage(_ track: ProgressMilestones.Track) -> some View {
        ZStack {
            Circle().stroke(.white.opacity(0.14), lineWidth: 2).padding(6)
            Circle().trim(from: 0, to: track.tierFraction)
                .stroke(track.emblem.tint.gradient, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(6)
            ProgressMedal(track: track, reduceMotion: reduceMotion, tilt: reduceMotion ? 0 : tilt)
        }
        .frame(width: 184, height: 184)
        .background {
            HStack(spacing: 172) {
                ForEach([false, true], id: \.self) { mirrored in
                    VStack(alignment: .trailing, spacing: 5) {
                        ForEach([48, 36, 24], id: \.self) { width in
                            Capsule().fill(track.emblem.tint.gradient).frame(
                                width: CGFloat(width),
                                height: 4
                            )
                        }
                    }
                    .rotationEffect(.degrees(16))
                    .scaleEffect(x: mirrored ? -1 : 1)
                }
            }.fixedSize()
        }
        .contentShape(Circle())
        .gesture(DragGesture().updating($tilt) { value, state, _ in
            state = min(45, max(-45, value.translation.width / 2))
        })
        .accessibilityHidden(true)
    }

    private func saveWeeklyGoal() {
        let before = goals.current
        Task {
            _ = await goals.replace(
                ProgressGoals(
                    workoutDaysPerWeek: workoutDays == 0 ? nil : workoutDays,
                    weightChangeKgPerWeek: before.weightChangeKgPerWeek
                ),
                ifCurrent: before
            )
        }
    }
}
