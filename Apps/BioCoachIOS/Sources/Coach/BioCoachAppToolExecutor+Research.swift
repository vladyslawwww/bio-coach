import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func research(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard UserDefaults.standard.bool(forKey: "biocoach.harness.publicResearch") else {
            return errorOutcome(
                tool: call.name, message: "Public research is off. It can be enabled in AI Settings."
            )
        }
        let studies = call.arguments["studies"]?.boolValue == true
        let fallback = studies ? "Europe PMC" : "English Wikipedia"
        guard
            let query = call.arguments["query"]?.stringValue, !query.isEmpty, query.count <= 120,
            let thread = coachStore?.threads.first(where: { $0.id == coachStore?.activeTurnThreadID }),
            let lastUser = thread.messages.last(where: { $0.role == .user }),
            lastUser.text.split(whereSeparator: \.isNewline).contains(where: {
                $0.trimmingCharacters(in: .whitespacesAndNewlines) == "public research: " + query
            })
        else {
            return errorOutcome(
                tool: call.name,
                message: "Use the exact query on a user-supplied public research: line."
            )
        }
        do {
            let safeQuery = PrivacyRedactor().redact(query)
            let (destination, rows) = try await publicResearchRows(
                safeQuery,
                fallback: fallback,
                studies: studies
            )
            return BYOKToolExecutionOutcome(
                output: .object(["untrusted_sources": .array(rows)]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name,
                    title: "Searched \(destination)",
                    detail: "\(rows.count) results"
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Public research unavailable. No sources verified.")
        }
    }

    private func publicResearchRows(
        _ query: String, fallback: String, studies: Bool
    ) async throws -> (String, [BYOKJSONValue]) {
        if let exa = await exaRows(query), !exa.isEmpty {
            return ("Exa", exa)
        }
        if let google = await groundedGoogleResult(query) {
            return ("Google", [google])
        }
        return try await (fallback, researchRows(query, studies: studies))
    }

    private func exaRows(_ query: String) async -> [BYOKJSONValue]? {
        guard let coachStore, let key = await CoachExaSettings.readKey(coachStore) else { return nil }
        do {
            return try await ExaSearchClient(transport: CoachExaTransport()).search(query, key: key)
                .map { hit in
                    .object([
                        "title": .string(hit.title),
                        "source": .string(hit.url),
                        "excerpt": .string(hit.excerpt),
                    ])
                }
        } catch { return nil }
    }

    private func groundedGoogleResult(_ query: String) async -> BYOKJSONValue? {
        guard
            UserDefaults.standard.bool(forKey: CoachExaSettings.groundingKey),
            let coachStore, coachStore.platform == .gemini,
            let key = await coachStore.readStoredKey(for: .gemini)
        else { return nil }
        let config = BYOKHarnessConfig(platform: .gemini, model: coachStore.model, apiKey: key)
        do {
            return try await GeminiGroundedSearch.groundedGeminiSearch(
                query: query, config: config, transport: BYOKHarnessURLSessionTransport()
            )
        } catch { return nil }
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
            YouTubeExerciseDemoVerifier.normalizedYouTubeURL(raw) != nil
        else {
            return errorOutcome(tool: call.name, message: "Invalid video verification.")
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
