import BioCoachDomain
import Foundation

extension BYOKHarnessAgent {
    @discardableResult
    func applySteering(state: inout Checkpoint, hooks: TurnHooks) async throws -> Bool {
        guard let updates = await hooks.steering?(), state.steer(updates) else { return false }
        try await hooks.checkpoint(state)
        return true
    }

    func drainPendingCalls(
        state: inout Checkpoint,
        executor: any BYOKHarnessToolExecutorProtocol,
        hooks: TurnHooks
    ) async throws {
        while let call = state.pendingCalls.first {
            try Task.checkCancellation()
            if researchBlocks(call, state: state, executor: executor) {
                state.rejectPendingCalls(message: "Apply changes in a separate turn after public research.")
                try await hooks.checkpoint(state)
                continue
            }
            let reads = Array(state.pendingCalls.prefix(while: executor.allowsParallelRead).prefix(6))
            if reads.count > 1 {
                try await recordParallelBatch(reads, state: &state, executor: executor, hooks: hooks)
            } else {
                state.executingCall = !executor.allowsParallelRead(call)
                try await hooks.checkpoint(state)
                await hooks.event?(.callingTool(name: call.name))
                let outcome = await executor.execute(call)
                state.record(outcome, for: call)
                try await hooks.checkpoint(state)
                await hooks.event?(.toolCompleted(outcome.actionRecord))
            }
            try await applySteering(state: &state, hooks: hooks)
        }
    }

    private func researchBlocks(
        _ call: BYOKToolCall, state: Checkpoint, executor: any BYOKHarnessToolExecutorProtocol
    ) -> Bool {
        state.actions
            .contains {
                ["research_topic", "web_search"].contains($0.toolName) && $0.title.hasPrefix("Searched")
            }
            && !executor.allowsParallelRead(call) && !call.name.hasPrefix("get_")
    }

    private func recordParallelBatch(
        _ calls: [BYOKToolCall],
        state: inout Checkpoint,
        executor: any BYOKHarnessToolExecutorProtocol,
        hooks: TurnHooks
    ) async throws {
        let outcomes = await parallelReads(calls, executor: executor, hooks: hooks)
        try Task.checkCancellation()
        for (call, outcome) in zip(calls, outcomes) {
            state.record(outcome, for: call)
        }
        try await hooks.checkpoint(state)
        for outcome in outcomes {
            await hooks.event?(.toolCompleted(outcome.actionRecord))
        }
    }

    func parallelReads(
        _ calls: [BYOKToolCall],
        executor: any BYOKHarnessToolExecutorProtocol,
        hooks: TurnHooks
    ) async -> [BYOKToolExecutionOutcome] {
        await withTaskGroup(of: (Int, BYOKToolExecutionOutcome).self) { group in
            for (index, call) in calls.enumerated() {
                group.addTask {
                    await hooks.event?(.callingTool(name: call.name))
                    return await (index, executor.execute(call))
                }
            }
            var completed: [(Int, BYOKToolExecutionOutcome)] = []
            for await result in group {
                completed.append(result)
            }
            return completed.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }
}
