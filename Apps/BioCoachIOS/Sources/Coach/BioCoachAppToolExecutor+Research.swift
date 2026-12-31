import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension BioCoachAppToolExecutor {
    func research(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard UserDefaults.standard.bool(forKey: "biocoach.harness.publicResearch") else {
            return errorOutcome(
                tool: call.name, message: "Public research is off. It can be enabled in AI Settings."
            )
        }
        let studies = call.arguments["studies"]?.boolValue == true
        var query = ""
        var contacted: [String] = []
        do {
            let name = try await IntakeDraftStore.local.load(profileID: "primary").answer(for: .preferredName)
            guard
                let prepared = PublicSearchQuery.prepare(
                    call.arguments["query"]?.stringValue ?? "",
                    personalTerms: [name].compactMap(\.self)
                )
            else {
                return errorOutcome(
                    tool: call.name,
                    message: "Search a public topic in up to 120 characters without names, emails, or IDs."
                )
            }
            query = prepared
            let rows = try await publicResearchRows(query, studies: studies, contacted: &contacted)
            return BYOKToolExecutionOutcome(
                output: .object(["untrusted_sources": .array(rows)]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name,
                    title: "Searched \(contacted.formatted(.list(type: .and)))",
                    detail: "“\(query)” · \(rows.count) results"
                )
            )
        } catch {
            let message = "Public research unavailable. No sources verified."
            guard !contacted.isEmpty else { return errorOutcome(tool: call.name, message: message) }
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(false), "error": .string(message)]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name,
                    title: "Search failed",
                    detail: "“\(query)” was sent to \(contacted.formatted(.list(type: .and)))"
                )
            )
        }
    }

    private func publicResearchRows(
        _ query: String, studies: Bool, contacted: inout [String]
    ) async throws -> [BYOKJSONValue] {
        if let exa = await exaRows(query, contacted: &contacted), !exa.isEmpty {
            return exa
        }
        if let google = await groundedGoogleResult(query, contacted: &contacted) {
            return [google]
        }
        contacted.append(studies ? "Europe PMC" : "English Wikipedia")
        return try await researchRows(query, studies: studies)
    }

    private func exaRows(_ query: String, contacted: inout [String]) async -> [BYOKJSONValue]? {
        guard let coachStore, let key = await CoachExaSettings.readKey(coachStore) else { return nil }
        contacted.append("Exa")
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

    private func groundedGoogleResult(
        _ query: String, contacted: inout [String]
    ) async -> BYOKJSONValue? {
        guard
            UserDefaults.standard.bool(forKey: CoachExaSettings.groundingKey),
            let coachStore, coachStore.platform == .gemini,
            let key = await coachStore.readStoredKey(for: .gemini)
        else { return nil }
        contacted.append("Google")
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
