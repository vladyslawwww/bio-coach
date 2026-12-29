import BioCoachCoach
import BioCoachDomain
import SwiftUI

struct FitNotesSessionTargetCard: View {
    let target: WorkoutRoutineExercise
    let today: [ExerciseSetLog]
    let prior: [ExerciseSetLog]
    let loadStepKg: Double
    let onApply: (Double) -> Void

    var body: some View {
        BioSurfaceCard(tint: BioColor.strength) {
            let finished = today.filter { !$0.isWarmup }.count
            let minReps = target.defaultReps
            let maxReps = target.maximumReps ?? minReps
            let reps = minReps == maxReps ? "\(minReps)" : "\(minReps)–\(maxReps)"
            LabeledContent("Working sets", value: "\(finished) / \(target.defaultSets)")
            ProgressView(value: Double(min(finished, target.defaultSets)), total: Double(target.defaultSets))
                .accessibilityLabel("Working sets completed")
            LabeledContent("Target", value: "\(reps) reps" + (target.targetRIR.map { " · \($0) RIR" } ?? ""))
            if let cue = target.coachingCue {
                Text(cue).font(.callout)
            }
            if
                let image = target.demoImage, image.hasPrefix("https://upload.wikimedia.org/wikipedia/"),
                let url = URL(string: image), url.host == "upload.wikimedia.org",
                let source = target.demoSource, source.hasPrefix("https://en.wikipedia.org/?curid="),
                let article = URL(string: source)
            {
                HStack {
                    Link("View photo", destination: url).accessibilityIdentifier("exercise.photo")
                    Link("Wikipedia source", destination: article).accessibilityIdentifier("exercise.source")
                }
            }
            if
                let video = target.demoVideo,
                let url = YouTubeExerciseDemoVerifier.normalizedYouTubeURL(video)
            {
                Link("Watch on YouTube", destination: url).accessibilityIdentifier("exercise.video")
            }
            if finished == 0, let nextLoad {
                Button("Use \(nextLoad.formatted(.number)) kg this session") { onApply(nextLoad) }
                    .font(.subheadline)
            }
        }
    }

    private var nextLoad: Double? {
        guard let ceiling = target.maximumReps, ceiling > target.defaultReps else { return nil }
        let working = prior.filter { !$0.isWarmup }
        guard
            working.count >= target.defaultSets,
            let baseLoad = target.defaultLoadKg ?? working.first?.loadKg, baseLoad > 0 else { return nil }
        let first = working.prefix(target.defaultSets)
        guard first.allSatisfy({
            $0.loadKg == baseLoad && $0.reps >= ceiling && $0.rir >= (target.targetRIR ?? 0)
        }) else { return nil }
        return baseLoad + loadStepKg
    }
}
