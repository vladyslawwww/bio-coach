import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    static let coachingTools = [
        tool(
            "calculate",
            "Arithmetic. percent_change uses a as the positive baseline and b as the new value.",
            props: [
                "operation": prop("string", "add, subtract, multiply, divide, percent_change"),
                "a": prop("number", "First operand"),
                "b": prop("number", "Second operand"),
            ],
            required: ["operation", "a", "b"]
        ),
        tool(
            "research_topic",
            "Search Wikipedia or Europe PMC. Public topics only. Requires user approval.",
            props: [
                "studies": prop("boolean", "True for scientific papers, false for Wikipedia and images"),
                "query": prop(
                    "string",
                    "Public topic, up to 120 characters. Never send personal data."
                ),
            ],
            required: ["query"]
        ),
        tool(
            "verify_demo",
            "Check a known YouTube video's title and channel before attaching it to a routine.",
            props: [
                "exercise": prop("string", "Exact exercise name"),
                "url": prop("string", "YouTube video URL"),
                "channel": prop("string", "Expected channel name"),
            ],
            required: ["exercise", "url", "channel"]
        ),
        tool(
            "schedule_check_in",
            "Request one local reminder. Automatic review on Coach open needs opt-in.",
            props: ["at": prop("string", "Future ISO 8601 timestamp with timezone, within 30 days")],
            required: ["at"]
        ),
    ]
}

extension BioCoachAppToolExecutor {
    func calculate(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        guard
            let operation = call.arguments["operation"]?.stringValue,
            let lhs = call.arguments["a"]?.doubleValue, let rhs = call.arguments["b"]?.doubleValue,
            let value = CoachCalculation.evaluate(operation, lhs, rhs)
        else {
            return errorOutcome(tool: call.name, message: "Invalid operation or undefined result")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["result": .number(value)]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Calculated \(operation)",
                detail: "\(lhs), \(rhs) → \(value)"
            )
        )
    }

    func research(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let studies = call.arguments["studies"]?.boolValue == true
        let destination = studies ? "Europe PMC" : "English Wikipedia"
        guard
            let query = call.arguments["query"]?.stringValue, !query.isEmpty, query.count <= 120,
            await approve("Send this search to \(destination)?\n\n\(query)")
        else {
            return errorOutcome(tool: call.name, message: "Search unavailable or declined. Do not retry.")
        }
        do {
            let rows = try await researchRows(query, studies: studies)
            readExternalContent = true
            return BYOKToolExecutionOutcome(
                output: .object(["untrusted_sources": .array(rows)]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name,
                    title: "Searched \(destination)",
                    detail: "\(query) · \(rows.count) results"
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "\(destination) unavailable. No sources verified.")
        }
    }

    private func researchRows(_ query: String, studies: Bool) async throws -> [BYOKJSONValue] {
        if studies {
            return try await CoachResearch.studies(query).map { study in
                .object([
                    "title": .string(study.title ?? ""),
                    "year": study.pubYear.map(BYOKJSONValue.string) ?? .null,
                    "source": study.source.map(BYOKJSONValue.string) ?? .null,
                    "abstract_excerpt": .string(String((study.abstractText ?? "").prefix(2400))),
                ])
            }
        }
        let pages = try await CoachResearch.search(query)
        return pages.map { page in
            if let image = page.image {
                researchImages[image] = page.source
            }
            return .object([
                "title": .string(page.title),
                "source": .string(page.source),
                "image": page.image.map(BYOKJSONValue.string) ?? .null,
                "excerpt": .string(String((page.extract ?? "").prefix(900))),
            ])
        }
    }

    func verifyDemo(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard
            let exercise = call.arguments["exercise"]?.stringValue,
            let channel = call.arguments["channel"]?.stringValue,
            let raw = call.arguments["url"]?.stringValue,
            let url = YouTubeExerciseDemoVerifier.normalizedYouTubeURL(raw),
            await approve("Check this video's public metadata with YouTube?\n\n\(url.absoluteString)")
        else {
            return errorOutcome(tool: call.name, message: "Invalid or declined video verification.")
        }
        let candidate = ExerciseDemoCandidate(exerciseName: exercise, youtubeURL: raw, source: channel)
        guard let verified = await YouTubeExerciseDemoVerifier().verifiedDemoURL(
            for: exercise,
            candidates: [candidate],
            preferredSources: [channel]
        ) else {
            return errorOutcome(
                tool: call.name,
                message: "Could not match the title and channel. Omit video."
            )
        }
        verifiedVideos[verified] = exercise
        return BYOKToolExecutionOutcome(
            output: .object(["video": .string(verified)]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Matched video metadata",
                detail: "\(exercise) · \(channel)"
            )
        )
    }
}
