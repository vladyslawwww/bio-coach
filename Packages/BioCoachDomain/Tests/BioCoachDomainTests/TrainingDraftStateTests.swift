import BioCoachDomain
import Foundation
import Testing

@Suite("Training draft state transitions")
struct TrainingDraftStateTests {
    @Test("AC-3: starting with a chosen recommendation preloads exercise, load, reps, and set target")
    func startAppliesRecommendationTarget() {
        var draft = TrainingDraftState()
        let recommendation = TrainingRecommendation(
            exerciseName: "Romanian Deadlift",
            action: .progressLoad,
            target: TrainingSetTarget(loadKg: 82.5, reps: 8, sets: 4),
            explanation: "Add load.",
            basedOnSessionCount: 3,
            isOverridden: true
        )

        draft.start(isMinimumViableSession: false, applying: recommendation)

        #expect(draft.isActive)
        #expect(draft.exerciseName == "Romanian Deadlift")
        #expect(draft.loadKg == 82.5)
        #expect(draft.reps == 8)
        #expect(draft.activeTarget == TrainingSetTarget(loadKg: 82.5, reps: 8, sets: 4))
    }

    @Test("AC-3: starting MVS caps applied target sets at two while preserving one-set deloads")
    func startMVSCapsAppliedTargetSets() {
        var draft = TrainingDraftState()
        let fullRecommendation = TrainingRecommendation(
            exerciseName: "Back Squat",
            action: .progressLoad,
            target: TrainingSetTarget(loadKg: 102.5, reps: 8, sets: 3),
            explanation: "Add load.",
            basedOnSessionCount: 1
        )
        draft.start(isMinimumViableSession: true, applying: fullRecommendation)
        #expect(draft.activeTarget == TrainingSetTarget(loadKg: 102.5, reps: 8, sets: 2))

        let deloadRecommendation = TrainingRecommendation(
            exerciseName: "Back Squat",
            action: .deload,
            target: TrainingSetTarget(loadKg: 90, reps: 8, sets: 1),
            explanation: "Deload.",
            basedOnSessionCount: 1
        )
        draft.start(isMinimumViableSession: true, applying: deloadRecommendation)
        #expect(draft.activeTarget == TrainingSetTarget(loadKg: 90, reps: 8, sets: 1))
    }

    @Test("AC-1: edit updates a logged set in place without removing it during editing")
    func editAndUpdateSetInPlace() throws {
        var draft = TrainingDraftState()
        let firstID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000010"))
        let secondID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000011"))

        draft.start(isMinimumViableSession: false, applying: nil)
        draft.exerciseName = "Bench Press"
        draft.loadKg = 70
        draft.reps = 8
        try draft.logSet(newID: firstID)

        let logged = try #require(draft.sets.first)
        draft.beginEditing(logged)
        #expect(draft.editingSetID == firstID)
        #expect(draft.sets.count == 1)

        draft.reps = 10
        draft.loadKg = 72.5
        try draft.logSet(newID: secondID)

        #expect(draft.editingSetID == nil)
        #expect(draft.sets.count == 1)
        #expect(draft.sets.first?.id == firstID)
        #expect(draft.sets.first?.loadKg == 72.5)
        #expect(draft.sets.first?.reps == 10)
    }

    @Test("AC-1: delete and undo restore the removed set at its original position")
    func deleteAndUndoRestoresOrder() throws {
        var draft = TrainingDraftState()
        let firstID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000020"))
        let secondID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000021"))

        draft.start(isMinimumViableSession: true, applying: nil)
        draft.reps = 8
        try draft.logSet(newID: firstID)
        draft.reps = 10
        try draft.logSet(newID: secondID)

        draft.beginEditing(draft.sets[0])
        draft.deleteSet(id: firstID)

        #expect(draft.editingSetID == nil)
        #expect(draft.sets.map(\.id) == [secondID])
        #expect(draft.canUndoDelete)

        draft.undoDelete()
        #expect(draft.sets.map(\.id) == [firstID, secondID])
        #expect(!draft.canUndoDelete)

        draft.discard()
        #expect(!draft.isActive)
        #expect(draft.sets.isEmpty)
        #expect(draft.activeTarget == nil)
    }
}
