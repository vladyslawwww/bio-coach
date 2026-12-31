import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    static let appRecordsTool = tool(
        "get_app_records",
        "Page through historical Bio-Coach records, including body readings and wellness logs.",
        props: [
            "dataset": prop(
                "string",
                "daily_health, workouts, measurements, water, caffeine, supplements, nutrition_targets, "
                    + "memory, chat_threads, or chat_messages."
            ),
            "thread_id": prop("string", "Required for chat_messages. Use the ID from chat_threads."),
            "start": prop("string", "Optional earliest timestamp, ISO-8601 or YYYY-MM-DD."),
            "end": prop("string", "Optional exclusive end timestamp, ISO-8601 or YYYY-MM-DD."),
            "offset": prop("integer", "Use next_offset from the previous page. Defaults to 0."),
        ],
        required: ["dataset"]
    )
}

extension BioCoachAppToolExecutor {
    func readAppRecords(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let arguments = call.arguments
        let start = arguments["start"].map { appleHealthDate($0.stringValue) } ?? .distantPast
        let end = arguments["end"].map { appleHealthDate($0.stringValue) } ?? .distantFuture
        let offset = arguments["offset"].map(\.intValue) ?? 0
        guard
            let start, let end, start < end, let offset, offset >= 0,
            let dataset = arguments["dataset"]?.stringValue
        else { return errorOutcome(
            tool: call.name,
            message: "Provide a dataset, valid dates, and a nonnegative offset."
        ) }
        do {
            let query = AppRecordQuery(start: start, end: end, offset: offset)
            let result = try await appRecordPage(dataset, arguments: arguments, query: query)
            return BYOKToolExecutionOutcome(
                output: result,
                actionRecord: CoachToolActionRecord(
                    toolName: call.name, title: "Read app records", detail: dataset
                )
            )
        } catch {
            return errorOutcome(
                tool: call.name,
                message: "Could not read the requested records. Check dataset and thread ID."
            )
        }
    }

    private func appRecordPage(
        _ dataset: String,
        arguments: [String: BYOKJSONValue],
        query: AppRecordQuery
    ) async throws -> BYOKJSONValue {
        switch dataset {
        case "daily_health": try query.page(health.snapshots, by: \.day)
        case "workouts": try query.page(trainingStore.state.history, by: \.startedAt)
        case "measurements":
            try await query.page(coachMeasurementRecords(), by: \.scheduledAt)
        case "water": try query.page(wellness.snapshot.waterLogs, by: \.loggedAt)
        case "caffeine": try query.page(wellness.snapshot.allCaffeineLogs, by: \.loggedAt)
        case "supplements": try query.page(wellness.snapshot.supplementLogs, by: \.loggedAt)
        case "nutrition_targets":
            try query.page(health.nutritionAgreement.map { [$0] } ?? [], by: \.weekStart)
        case "memory": try await query.page(memoryRepository.loadMemories(), by: \.updatedAt)
        default: try await chatRecordPage(dataset, arguments: arguments, query: query)
        }
    }

    private func coachMeasurementRecords() async throws -> [MeasurementCheckIn] {
        let records = try await measurements.repository.snapshot().checkIns
        guard !reviewOnly, UserDefaults.standard.bool(forKey: CoachCalendarPreferences.rawHealthKey) else {
            return records.map { record in
                MeasurementCheckIn(
                    id: record.id,
                    scheduledAt: record.scheduledAt,
                    readings: record.readings.filter { $0.source == .manualEntry },
                    progressPhotoIDs: [],
                    skippedPhoto: record.skippedPhoto,
                    completedAt: record.completedAt
                )
            }
        }
        return records
    }

    private func chatRecordPage(
        _ dataset: String,
        arguments: [String: BYOKJSONValue],
        query: AppRecordQuery
    ) async throws -> BYOKJSONValue {
        switch dataset {
        case "chat_threads":
            try await query.page(chatThreads().map(ChatThreadSummary.init), by: \.updatedAt)
        case "chat_messages":
            try await query.page(chatMessages(threadID: arguments["thread_id"]?.stringValue), by: \.createdAt)
        default: throw AppRecordQuery.InvalidRequest()
        }
    }

    private func chatThreads() async throws -> [CoachChatThread] {
        guard let coachStore else { throw AppRecordQuery.InvalidRequest() }
        return try await coachStore.threadRepo.loadThreads()
    }

    private func chatMessages(threadID: String?) async throws -> [CoachChatMessage] {
        guard
            let id = threadID.flatMap(UUID.init(uuidString:)),
            let thread = try await chatThreads().first(where: { $0.id == id })
        else { throw AppRecordQuery.InvalidRequest() }
        return thread.messages.map {
            CoachChatMessage(id: $0.id, role: $0.role, text: $0.text, createdAt: $0.createdAt)
        }
    }
}

private struct ChatThreadSummary: Encodable {
    let id: UUID
    let title: String
    let updatedAt: Date

    init(_ thread: CoachChatThread) {
        id = thread.id
        title = thread.title
        updatedAt = thread.updatedAt
    }
}

private struct AppRecordQuery {
    struct InvalidRequest: Error {}

    let start: Date
    let end: Date
    let offset: Int

    func page<Record: Encodable>(
        _ records: [Record],
        by timestamp: KeyPath<Record, Date>
    ) throws -> BYOKJSONValue {
        let sorted = records.filter { $0[keyPath: timestamp] >= start && $0[keyPath: timestamp] < end }
            .sorted { $0[keyPath: timestamp] > $1[keyPath: timestamp] }
        let page = Array(sorted.dropFirst(offset).prefix(30))
        let nextOffset = offset + page.count
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(page)
        return try .object([
            "records": JSONDecoder().decode(BYOKJSONValue.self, from: data),
            "next_offset": nextOffset < sorted.count ? .number(Double(nextOffset)) : .null,
        ])
    }
}
