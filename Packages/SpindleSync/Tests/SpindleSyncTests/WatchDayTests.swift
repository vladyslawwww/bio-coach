import Foundation
import SpindleDomain
import SpindleSync
import Testing

private let t0 = Date(timeIntervalSince1970: 1_760_000_000)
private let dayID = DailyHealthSnapshot.dayIdentifier(for: t0, calendar: .current)

private func glance(water: Int = 0, steps: [String] = ["stack", "close"]) -> TodayGlance {
    TodayGlance(
        dayID: dayID,
        isPaused: false,
        steps: steps.map {
            .init(
                id: $0, title: $0, detail: "", kind: .eveningCloseout, slot: .evening, finishesWithTap: true
            )
        },
        goals: [],
        water: .init(loggedMillilitres: water, routine: .standard),
        slotStarts: [.init(slot: .evening, date: .distantPast)]
    )
}

private func handoff(_ day: TodayGlance, confirmed: [UUID] = [], after seconds: Double = 0) -> WatchHandoff {
    WatchHandoff(
        days: [day],
        recentExercises: [],
        restSeconds: 90,
        confirmed: confirmed,
        sentAt: t0 + seconds
    )
}

@Suite("The day on the Watch")
struct WatchDayTests {
    @Test("A tap shows at once and is not counted twice when the iPhone confirms it")
    func tapThenConfirmation() {
        var day = WatchDay()
        #expect(day.days.isEmpty)
        day.receive(handoff(glance()))
        let bottle = WatchAction(action: .logBottle, date: t0)
        let step = WatchAction(action: .finishStep(id: "stack", dayID: dayID), date: t0)
        day.add(bottle)
        day.add(step)
        #expect(day.days.map(\.water.loggedMillilitres) == [750])
        #expect(day.days[0].steps.map(\.id) == ["close"])

        // The iPhone sent this before it heard about either tap.
        day.receive(handoff(glance(), after: 1))
        #expect(day.days.map(\.water.loggedMillilitres) == [750])

        day.receive(handoff(glance(water: 750), confirmed: [bottle.id], after: 2))
        #expect(day.days.map(\.water.loggedMillilitres) == [750])
        #expect(day.days[0].steps.map(\.id) == ["close"])
        #expect(day.waiting == [step])
    }

    @Test("An older message that arrives late changes nothing")
    func lateMessage() {
        var day = WatchDay()
        day.receive(handoff(glance(water: 750), after: 5))
        day.receive(handoff(glance(), after: 4))
        #expect(day.days[0].water.loggedMillilitres == 750)
    }

    @Test("Records read before the newest confirmed tap are recognised as old")
    func follows() {
        let ids = [UUID(), UUID(), UUID()]
        #expect(ids.follows([]))
        #expect(ids.follows(Array(ids.prefix(2))))
        #expect(ids.suffix(2).map(\.self).follows(ids))
        #expect(!Array(ids.prefix(2)).follows(ids))
        #expect(![UUID]().follows(ids))
    }

    @Test("A tap from another day leaves this one alone")
    func otherDay() {
        var day = WatchDay()
        day.receive(handoff(glance()))
        day.add(WatchAction(action: .logBottle, date: t0 - 2 * 86400))
        day.add(WatchAction(action: .finishStep(id: "stack", dayID: "2000-01-01"), date: t0))
        #expect(day.days == [glance()])
    }
}

private actor LockedPhone {
    private(set) var saved: [WatchAction] = []
    var isLocked = false

    func setLocked(_ locked: Bool) {
        isLocked = locked
    }

    func save(_ action: WatchAction) throws {
        guard !isLocked else { throw CocoaError(.fileReadNoPermission) }
        saved.append(action)
    }
}

private actor LockedReceiver: WatchSessionReceiving {
    var isLocked = true
    let id = UUID()

    func unlock() {
        isLocked = false
    }

    func receive(_: Data) -> WatchReceiveReceipt {
        WatchReceiveReceipt(sessionID: id, status: isLocked ? .retryLater : .accepted)
    }
}

private actor Box {
    private var inbox: WatchInbox?

    func set(_ inbox: WatchInbox) {
        self.inbox = inbox
    }

    func deliver(_ tap: WatchAction) async {
        do {
            try await inbox?.receive(tap)
            await inbox?.performHeld()
        } catch {
            Issue.record(error)
        }
    }

    func confirmed() async -> [UUID] {
        do {
            return try await inbox?.confirmed() ?? []
        } catch {
            Issue.record(error)
            return []
        }
    }
}

@Suite("What the iPhone takes in from the Watch")
struct WatchInboxTests {
    private let file = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString).appending(path: "inbox.json")

    private func inbox(
        _ phone: LockedPhone,
        receiver: any WatchSessionReceiving = LockedReceiver(),
        onPerformed: @escaping @Sendable () async -> Void = {}
    ) -> WatchInbox {
        WatchInbox(
            file: file,
            receiver: receiver,
            perform: { try await phone.save($0) },
            onPerformed: onPerformed
        )
    }

    @Test("The day is shown again only once the saved taps count as confirmed")
    func showsAfterConfirming() async throws {
        let (shows, shown) = AsyncStream.makeStream(of: [UUID].self)
        let phone = LockedPhone()
        let taps = [0.0, 1].map { WatchAction(action: .logBottle, date: t0 + $0) }
        let box = Box()
        let inbox = inbox(phone) { await shown.yield(box.confirmed()) }
        await box.set(inbox)
        await inbox.performHeld()
        for tap in taps {
            try await inbox.receive(tap)
        }
        await inbox.performHeld()
        await inbox.performHeld()
        shown.finish()
        var seen: [[UUID]] = []
        for await confirmed in shows {
            seen.append(confirmed)
        }
        #expect(seen == [taps.map(\.id)])
    }

    @Test("A tap that arrives while the last one is being shown is saved and shown too")
    func arrivesWhileShowing() async throws {
        let phone = LockedPhone()
        let box = Box()
        let taps = [0.0, 1].map { WatchAction(action: .logBottle, date: t0 + $0) }
        let inbox = inbox(phone) {
            guard await phone.saved == [taps[0]] else { return }
            await box.deliver(taps[1])
        }
        await box.set(inbox)
        try await inbox.receive(taps[0])
        await inbox.performHeld()
        #expect(await phone.saved == taps)
    }

    @Test("The same tap delivered twice counts once, also after a relaunch")
    func deliveredTwice() async throws {
        let phone = LockedPhone()
        let tap = WatchAction(action: .logBottle, date: t0)
        let first = inbox(phone)
        try await first.receive(tap)
        try await first.receive(tap)
        await first.performHeld()
        try await first.receive(tap)
        await first.performHeld()
        let second = inbox(phone)
        try await second.receive(tap)
        await second.performHeld()
        #expect(await phone.saved == [tap])
        #expect(try await second.confirmed() == [tap.id])
    }

    @Test("Taps that arrive while the iPhone is locked are saved in order after unlocking")
    func locked() async throws {
        let phone = LockedPhone()
        await phone.setLocked(true)
        let taps = [
            WatchAction(action: .logBottle, date: t0),
            WatchAction(action: .finishStep(id: "stack", dayID: dayID), date: t0 + 1),
        ]
        let first = inbox(phone)
        for tap in taps {
            try await first.receive(tap)
            await first.performHeld()
        }
        #expect(await phone.saved.isEmpty)
        #expect(try await first.confirmed().isEmpty)

        await phone.setLocked(false)
        let relaunched = inbox(phone)
        #expect(await relaunched.retry().isEmpty)
        #expect(await phone.saved == taps)
        #expect(try await relaunched.confirmed() == taps.map(\.id))
    }

    @Test("A workout that could not be stored gets its receipt after unlocking, once")
    func lockedWorkout() async {
        let receiver = LockedReceiver()
        let inbox = inbox(LockedPhone(), receiver: receiver)
        let payload = Data("workout".utf8)
        #expect(await inbox.receiveSession(payload).status == .retryLater)
        #expect(await inbox.receiveSession(payload).status == .retryLater)
        #expect(await inbox.retry().isEmpty)
        await receiver.unlock()
        #expect(await inbox.retry().map(\.status) == [.accepted])
        #expect(await inbox.retry().isEmpty)
        #expect(await inbox.receiveSession(payload).status == .accepted)
    }

    @Test("A damaged inbox is reported instead of being written over")
    func damaged() async throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data("broken".utf8).write(to: file)
        let inbox = inbox(LockedPhone())
        await #expect(throws: (any Error).self) {
            try await inbox.receive(WatchAction(action: .logBottle, date: t0))
        }
        #expect(await inbox.retry().isEmpty)
        #expect(try Data(contentsOf: file) == Data("broken".utf8))
    }
}
