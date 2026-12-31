import BioCoachDomain
import Foundation
import Testing

@Suite("Guarded undo")
struct GuardedUndoTests {
    private func goals(_ calories: Int) -> NutritionDailyTarget {
        NutritionDailyTarget(caloriesKcal: calories, proteinGrams: 160)
    }

    @Test("Undo applies to the value it wrote and refuses after a later edit")
    func refusesLaterEdit() {
        let undo = GuardedUndo(expected: goals(2200), previous: nil)
        #expect(undo.applies(to: goals(2200)))
        #expect(!undo.applies(to: goals(2500)))
        #expect(!undo.applies(to: nil))
    }

    @Test("Undo of a removal applies only while the value is still absent")
    func removal() {
        let undo = GuardedUndo(expected: nil, previous: goals(2200))
        #expect(undo.applies(to: nil))
        #expect(!undo.applies(to: goals(2500)))
    }

    @Test("Saved payloads keep both values and never mistake an older payload for a guarded one")
    func payloads() throws {
        let undo = GuardedUndo(expected: goals(2200), previous: goals(2000))
        let data = try JSONEncoder().encode(undo)
        #expect(try JSONDecoder().decode(GuardedUndo<NutritionDailyTarget>.self, from: data) == undo)
        let older = try JSONEncoder().encode(goals(2000))
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(GuardedUndo<NutritionDailyTarget>.self, from: older)
        }
    }
}
