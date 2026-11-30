import BioCoachDomain
import BioCoachPersistence
import SwiftUI

struct StarterWeekReviewContext {
    let store: TrainingSessionStore
    let starter: TrainingRecommendation
}

extension BYOKView {
    @ViewBuilder var starterReviewSection: some View {
        if let review = proposedStarterUpdate {
            Section("Review your next workout") {
                Text(review.recommendation.exerciseName).font(.headline)
                let target = review.recommendation.target
                LabeledContent("Sets and reps", value: "\(target.sets) × \(target.reps)")
                if let kilograms = target.loadKg {
                    LabeledContent("Load") { Text(kilograms.formatted() + " kg") }
                }
                Text(review.recommendation.explanation).foregroundStyle(.secondary)
                Button("Keep Suggestion") { run { await keepStarterReview(review) } }
                Button("Keep current plan", role: .cancel) {
                    proposedStarterUpdate = nil
                    starterReviewStatus = "Kept your current plan."
                }
            }
            .disabled(busy)
        }
        if let starterReviewStatus {
            Section { Text(starterReviewStatus).foregroundStyle(.secondary) }
        }
    }

    func checkStarterWeek() async {
        guard let starterReview else { return }
        do {
            proposedStarterUpdate = try await starterReview.store.coordinator.reviewStarterWeek(
                starterReview.starter
            )
            if proposedStarterUpdate == nil {
                starterReviewStatus = "No starter-week change is available from your saved workout records."
            }
        } catch {
            starterReviewStatus = "Could not review your saved workouts. Your current plan is still active."
        }
    }

    private func keepStarterReview(_ review: StarterWeekReview) async {
        guard let starterReview else { return }
        do {
            let kept = try await starterReview.store.coordinator.keepStarterWeekReview(
                review,
                starter: starterReview.starter
            )
            proposedStarterUpdate = nil
            starterReviewStatus = kept
                ? "Saved the target for your next workout."
                : "Your plan or workout evidence changed. Ask again to review the latest records."
        } catch {
            starterReviewStatus = "Could not save the target. Try keeping the suggestion again."
        }
    }
}
