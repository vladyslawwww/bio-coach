import Foundation
import SpindleDomain
import Testing

@Suite("Suggestion memory")
struct SuggestionMemoryTests {
    private let now = Date(timeIntervalSince1970: 1_775_030_400)
    private let base = AdjustableSettings(routine: .standard, food: NutritionDailyTarget(
        caloriesKcal: 2400, proteinGrams: 160
    ))
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func suggestion(_ from: SuggestedSetting, _ to: SuggestedSetting) -> Suggestion {
        Suggestion(from: from, to: to, title: "Title", reason: "Reason", pillar: .food)
    }

    private func days(_ count: Double) -> Date {
        now.addingTimeInterval(count * 86400)
    }

    @Test("Every setting can be changed and put back", arguments: [
        (.place(.weighIn, .morning), .place(.weighIn, nil)),
        (.place(.workoutOrMVS, .daytime), .place(.workoutOrMVS, .evening)),
        (.everyDays(.weighIn, 1), .everyDays(.weighIn, 3)),
        (.steps(7000), .steps(5500)),
        (.workouts(4), .workouts(3)),
        (.checkIns(5), .checkIns(2)),
        (
            .food(NutritionDailyTarget(caloriesKcal: 2400, proteinGrams: 160)),
            .food(NutritionDailyTarget(caloriesKcal: 2150, proteinGrams: 150))
        ),
    ] as [(SuggestedSetting, SuggestedSetting)])
    func roundTrip(from: SuggestedSetting, to: SuggestedSetting) throws {
        #expect(from.key == to.key)
        let changed = try to.applied(to: base)
        #expect(changed != base)
        #expect(try SuggestionMemory.undoing([suggestion(from, to)], in: changed) == base)
    }

    @Test("Undoing everything takes back each change")
    func undoAll() throws {
        let both = [
            suggestion(.steps(7000), .steps(5500)),
            suggestion(.place(.eveningCloseout, .evening), .place(.eveningCloseout, nil)),
        ]
        let changed = try both.reduce(base) { try $1.to.applied(to: $0) }
        #expect(try SuggestionMemory.undoing(both, in: changed) == base)
    }

    @Test("Undo leaves a later change by hand alone")
    func undoRespectsHand() throws {
        let byHand = try SuggestedSetting.steps(9000).applied(to: base)
        let tried = suggestion(.steps(7000), .steps(5500))
        #expect(try SuggestionMemory.undoing([tried], in: byHand) == byHand)
    }

    @Test("A tried suggestion is in use and not asked again for 28 days")
    func tried() throws {
        let change = suggestion(.steps(7000), .steps(5500))
        var memory = SuggestionMemory()
        memory.look(at: base, now: now)
        let after = try change.to.applied(to: base)
        memory.tried(change, leaving: after, now: now)
        memory.look(at: after, now: now)
        #expect(memory.inUse == [change])
        #expect(memory.open([change], now: days(27.9)).isEmpty)
        #expect(memory.open([change], now: days(28)) == [change])
    }

    @Test("A second change to one setting goes back to the first value")
    func mergedUndo() throws {
        var memory = SuggestionMemory()
        try memory.tried(
            suggestion(.workouts(5), .workouts(4)),
            leaving: SuggestedSetting.workouts(4).applied(to: base),
            now: now
        )
        let after = try SuggestedSetting.workouts(3).applied(to: base)
        memory.tried(suggestion(.workouts(4), .workouts(3)), leaving: after, now: days(30))
        #expect(memory.inUse.map(\.from) == [.workouts(5)])
        #expect(memory.inUse.map(\.to) == [.workouts(3)])
    }

    @Test("Going back to the first value can be undone too")
    func thereAndBack() throws {
        let off = suggestion(.place(.weighIn, .morning), .place(.weighIn, nil))
        let back = suggestion(off.to, off.from)
        var memory = SuggestionMemory()
        try memory.tried(off, leaving: off.to.applied(to: base), now: now)
        memory.tried(back, leaving: base, now: days(5))
        #expect(memory.inUse == [back])
        #expect(try SuggestionMemory.undoing(memory.inUse, in: base).holds(off.to))
    }

    @Test("An answer about a step holds for all of that step, and for no other")
    func wholeStep() throws {
        let joins = suggestion(.place(.weighIn, nil), .place(.weighIn, .morning))
        let rarer = suggestion(.everyDays(.weighIn, 1), .everyDays(.weighIn, 3))
        let other = suggestion(.place(.eveningCloseout, .evening), .place(.eveningCloseout, nil))
        let off = try joins.from.applied(to: base)
        var tried = SuggestionMemory()
        tried.tried(joins, leaving: base, now: now)
        #expect(tried.open([rarer, other], now: days(27)) == [other])
        #expect(tried.open([rarer, other], now: days(28)) == [rarer, other])

        var byHand = SuggestionMemory()
        byHand.look(at: off, now: now)
        byHand.look(at: base, now: now)
        #expect(byHand.open([rarer, other], now: days(27)) == [other])
    }

    @Test("A no and an undo both last 90 days")
    func refusedAndUndone() throws {
        let change = suggestion(.steps(7000), .steps(5500))
        var refused = SuggestionMemory()
        refused.refused(change, now: now)
        #expect(refused.open([change], now: days(89)).isEmpty)
        #expect(refused.open([change], now: days(90)) == [change])

        var undone = SuggestionMemory()
        try undone.tried(change, leaving: change.to.applied(to: base), now: now)
        undone.undid([change], leaving: base, now: now)
        #expect(undone.inUse.isEmpty)
        #expect(undone.open([change], now: days(89)).isEmpty)
        #expect(undone.open([change], now: days(90)) == [change])
    }

    @Test("What was changed by hand is left alone, and can no longer be undone as a suggestion")
    func changedByHand() throws {
        let steps = suggestion(.steps(7000), .steps(5500))
        let checkIns = suggestion(.checkIns(5), .checkIns(2))
        var memory = SuggestionMemory()
        let after = try steps.to.applied(to: base)
        memory.tried(steps, leaving: after, now: now)
        try memory.look(at: SuggestedSetting.steps(8000).applied(to: after), now: days(40))
        #expect(memory.inUse.isEmpty)
        #expect(memory.open([steps, checkIns], now: days(67)) == [checkIns])
        #expect(memory.open([steps, checkIns], now: days(68)) == [steps, checkIns])
    }

    @Test("A step joins the list in the part of the day it is done in, and leaves again")
    func joins() throws {
        let coffee = suggestion(.place(.caffeineLog, nil), .place(.caffeineLog, .daytime))
        #expect(base.holds(coffee.from))
        let after = try coffee.to.applied(to: base)
        #expect(after.holds(coffee.to))
        #expect(after.routine.item(kind: .caffeineLog)?.slot == .daytime)
        #expect(try SuggestionMemory.undoing([coffee], in: after).holds(coffee.from))
    }

    @Test("What a goal needs does not wait for a trial to settle, but a no and a change by hand hold")
    func neededOffers() throws {
        let removed = suggestion(.place(.weighIn, .morning), .place(.weighIn, nil))
        let needed = Suggestion(
            from: removed.to, to: removed.from, title: "", reason: "", pillar: .food, isNeeded: true
        )
        let after = try removed.to.applied(to: base)
        var tried = SuggestionMemory()
        tried.tried(removed, leaving: after, now: now)
        #expect(tried.open([needed], now: days(5)) == [needed])
        #expect(tried.open([suggestion(needed.from, needed.to)], now: days(5)).isEmpty)
        tried.refused(needed, now: days(5))
        #expect(tried.open([needed], now: days(30)).isEmpty)

        var byHand = SuggestionMemory()
        byHand.look(at: base, now: now)
        byHand.look(at: after, now: now)
        #expect(byHand.open([needed], now: days(5)).isEmpty)
    }

    @Test("The first look does not count as a change")
    func firstLook() {
        let change = suggestion(.steps(7000), .steps(5500))
        var memory = SuggestionMemory()
        memory.look(at: base, now: now)
        #expect(memory.open([change], now: now) == [change])
    }

    @Test("The day brings up the first one, and nothing more after an answer")
    func oneADay() {
        let first = suggestion(.steps(7000), .steps(5500))
        let second = suggestion(.checkIns(5), .checkIns(2))
        var memory = SuggestionMemory()
        #expect(memory.offer(from: [first, second], now: now, calendar: calendar) == first)
        memory.refused(first, now: now)
        #expect(memory.offer(from: [second], now: now, calendar: calendar) == nil)
        #expect(memory.offer(from: [second], now: days(1), calendar: calendar) == second)
    }

    @Test("Survives being saved")
    func codable() throws {
        var memory = SuggestionMemory()
        memory.look(at: base, now: now)
        memory.tried(suggestion(.steps(7000), .steps(5500)), leaving: base, now: now)
        let data = try JSONEncoder().encode(memory)
        #expect(try JSONDecoder().decode(SuggestionMemory.self, from: data) == memory)
    }
}
