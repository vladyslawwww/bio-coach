import SpindleClew
import SpindleDomain
import SpindlePersistence

extension SpindleAppToolExecutor {
    func readClewProfile(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        do {
            let profile = try await IntakeDraftStore.local.load(profileID: "primary")
            let answers = Dictionary(uniqueKeysWithValues: profile.answers.map {
                ($0.key.rawValue, BYOKJSONValue.string($0.value))
            })
            let ageYears = profile.answer(for: .age).flatMap(Int.init).flatMap {
                (1 ... 125).contains($0) ? $0 : nil
            }
            return BYOKToolExecutionOutcome(
                output: .object([
                    "answers": .object(answers),
                    "age_years": ageYears.map { .number(Double($0)) } ?? .null,
                    "complete": .bool(profile.isComplete),
                ]),
                actionRecord: ClewToolActionRecord(
                    toolName: call.name, title: "Read Clew Survey", detail: "\(answers.count) answered"
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Could not load the Clew Survey.")
        }
    }
}
