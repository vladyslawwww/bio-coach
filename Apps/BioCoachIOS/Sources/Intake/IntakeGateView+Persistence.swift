import BioCoachDomain
import BioCoachPersistence
import SwiftUI

extension IntakeGateView {
    func loadDraft(isRetry: Bool = false) {
        Task {
            do {
                guard !startsWithLoadError || isRetry else {
                    loadFailed = true
                    return
                }
                for (question, answer) in initialAnswers {
                    try await store.save(answer, for: question, profileID: profileID)
                }
                draft = try await store.load(profileID: profileID)
                if draft?.hasContinued == true {
                    starterWeek = try await starterWeekRepository.load(profileID: profileID)
                    if starterWeek == nil, let draft, draft.isComplete {
                        let generated = try StarterWeekGenerator().generate(answers: draft.answers)
                        try await starterWeekRepository.save(generated, profileID: profileID)
                        starterWeek = generated
                    }
                }
                loadFailed = false
            } catch {
                loadFailed = true
            }
        }
    }

    func saveStarterWeek(from completedDraft: IntakeDraft) {
        Task {
            do {
                starterWeekSaveFailed = false
                let generated = try StarterWeekGenerator().generate(answers: completedDraft.answers)
                try await starterWeekRepository.save(generated, profileID: profileID)
                try await store.complete(profileID: profileID)
                starterWeek = generated
                starterWeekSaveFailed = false
                didContinue = true
            } catch {
                starterWeekSaveFailed = true
            }
        }
    }
}
