import Foundation
import SpindleClew
import SpindleDomain

/// Sample conversations for the launch scenarios.
extension AppRootView {
    static func clewThreads(for scenario: AppLaunchScenario) -> [ClewChatThread] {
        guard scenario == .clewPopulated || scenario == .clewResponding || scenario == .clewInterrupted
        else {
            return []
        }
        let now = Date()
        var thread = ClewChatThread(
            title: "Upper/Lower split",
            messages: [
                ClewChatMessage(
                    role: .user,
                    text: "Build me a 4-day Upper/Lower routine",
                    createdAt: now
                ),
                ClewChatMessage(
                    role: .assistant,
                    text: "Created Upper A and Lower A in your workout routines. Start either one any time.",
                    toolActions: [
                        ClewToolActionRecord(
                            toolName: "save_routine",
                            title: "Saved routine upper A",
                            detail: "5 exercises",
                            isMutation: true
                        ),
                    ],
                    createdAt: now.addingTimeInterval(2)
                ),
            ],
            createdAt: now
        )
        if scenario == .clewPopulated {
            thread = componentMessages(now: now).reduce(thread) { $0.appending($1) }
        }
        if scenario == .clewInterrupted {
            thread = thread.appending(ClewChatMessage(
                role: .user,
                text: "Adjust Lower A for knee comfort",
                createdAt: now.addingTimeInterval(5)
            ))
            if let pending = sampleInterruptedRun() {
                thread = thread.savingPendingTurn(pending)
            }
        }
        return [thread]
    }

    /// A reply cut off inside its component, as it looks halfway through streaming.
    static let streamingComponentReply = """
    Your weekly sets are up. Back still gets the least work.
    ```openui
    root = Stack([sets])
    sets = BarChart("Weekly sets", "sets", ["Chest", "Ba
    """

    private static func componentMessages(now: Date) -> [ClewChatMessage] {
        [
            ClewChatMessage(
                role: .user,
                text: "Is my split balanced?",
                createdAt: now.addingTimeInterval(3)
            ),
            ClewChatMessage(role: .assistant, text: balanceReply, createdAt: now.addingTimeInterval(4)),
            ClewChatMessage(role: .user, text: "How is my cut going?", createdAt: now.addingTimeInterval(5)),
            ClewChatMessage(
                role: .assistant,
                text: weightReply(now: now),
                createdAt: now.addingTimeInterval(6)
            ),
        ]
    }

    private static let balanceReply = """
    Mostly. **Back gets the least work**, so add two rowing sets.
    ```openui
    root = Stack([sets, plan, next])
    sets = BarChart("Weekly sets", "sets", ["Chest", "Back", "Quads", "Hamstrings"], [14, 8, 12, 10])
    plan = Steps("Next week", [Step("Upper A", "Add 2 sets of chest-supported rows"), Step("Lower A")])
    next = Replies(["Add the rows"])
    ```
    """

    private static func weightReply(now: Date) -> String {
        let weights = [84.1, 83.8, 83.9, 83.2, 82.9, 82.6, 82.4]
        let dates = weights.indices.map { index in
            let day = now.addingTimeInterval(Double(index - weights.count) * 7 * 86400)
            return "\"\(day.formatted(.iso8601.year().month().day()))\""
        }
        return """
        Your weight is falling slowly while your lifts hold. **Keep the current calories.**
        ```openui
        root = Stack([numbers, trend, next])
        numbers = Stats([Stat("Weight", "82.4 kg", "1.7 kg less"), Stat("Bench 1RM", "104 kg", "No change")])
        trend = TrendChart("Weight", "kg", [\(dates.joined(separator: ", "))], \(weights), "food")
        next = Replies(["Plan next week", "Show my weekly sets"])
        ```
        """
    }

    private static func sampleInterruptedRun() -> Data? {
        do {
            let checkpoint = try BYOKHarnessAgent.emptyCheckpoint(
                platform: .gemini,
                model: "gemini-3.5-flash-lite"
            )
            let run = ClewHarnessStore.PendingRun(
                platform: BYOKPlatform.gemini.rawValue,
                checkpoint: checkpoint,
                draft: "Drafting a lower-impact Lower A variation..."
            )
            return try JSONEncoder().encode(run)
        } catch {
            return nil
        }
    }
}
