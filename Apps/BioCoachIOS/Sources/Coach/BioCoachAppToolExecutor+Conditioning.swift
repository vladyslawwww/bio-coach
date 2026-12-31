import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension BioCoachToolCatalog {
    static let conditioningTools = [
        tool(
            "log_cardio",
            "Log a completed cardio, conditioning, mobility or rehab session. Supply only observed metrics.",
            props: [
                "activity": prop("string", "Activity name, such as walk, running, cycling, or mobility"),
                "started_at": prop("string", "ISO-8601 local date and time with offset; defaults to now"),
                "duration_seconds": prop("integer", "Total seconds"),
                "distance_m": prop("number", "Optional distance in metres"),
                "avg_hr_bpm": prop("integer", "Optional average heart rate"),
                "max_hr_bpm": prop("integer", "Optional maximum heart rate"),
                "hr_zone_seconds": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("integer")]),
                ]),
                "avg_watts": prop("number", "Optional average power in watts"),
                "rpe": prop("integer", "Optional perceived exertion from 0 to 10"),
                "notes": prop("string", "Optional session or mobility notes"),
            ],
            required: ["activity", "duration_seconds"]
        ),
        tool(
            "get_cardio",
            "Read recent manual conditioning sessions and imported activity summaries.",
            props: ["limit": prop("integer", "Maximum entries per source, default 20")]
        ),
        tool(
            "delete_cardio",
            "Remove a manually logged conditioning session.",
            props: ["id": prop("string", "Manual session UUID from get_cardio")],
            required: ["id"]
        ),
    ]
}

extension BioCoachAppToolExecutor {
    func executeConditioningTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "log_cardio": await logCardio(call)
        case "get_cardio": await readCardio(call)
        case "delete_cardio": await deleteCardio(call)
        default: nil
        }
    }

    private func logCardio(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let args = call.arguments
        let now = health.now()
        let started = args["started_at"].map { appleHealthDate($0.stringValue) }
            ?? args["duration_seconds"]?.intValue.map { now.addingTimeInterval(-Double($0)) }
        let zoneValues = args["hr_zone_seconds"]?.arrayValue
        let zones = zoneValues?.compactMap(\.intValue)
        guard
            let activity = args["activity"]?.stringValue, let duration = args["duration_seconds"]?.intValue,
            let started, started <= now, zones?.count == zoneValues?.count,
            args["started_at"] == nil || started.addingTimeInterval(Double(duration)) <= now
        else {
            return errorOutcome(tool: call.name, message: "Provide an activity, start time, and duration.")
        }
        do {
            let session = try ConditioningSession(
                activity: activity,
                startedAt: started,
                durationSeconds: duration,
                distanceMeters: args["distance_m"]?.doubleValue,
                averageHeartRateBPM: args["avg_hr_bpm"]?.intValue,
                maxHeartRateBPM: args["max_hr_bpm"]?.intValue,
                heartRateZoneSeconds: zones,
                averagePowerWatts: args["avg_watts"]?.doubleValue,
                perceivedExertion: args["rpe"]?.intValue,
                notes: args["notes"]?.stringValue
            )
            try await conditioningRepository.save(session)
            onDataChanged()
            return settingChange(
                call,
                title: "Logged \(session.activity)",
                undo: "delete_cardio:\(session.id)"
            )
        } catch { return errorOutcome(tool: call.name, message: "Could not log the conditioning session.") }
    }

    private func readCardio(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        do {
            let limit = min(max(call.arguments["limit"]?.intValue ?? 20, 1), 50)
            let manual = try await conditioningRepository.sessions().prefix(limit)
            let imported = health.snapshots.flatMap(\.importedActivities)
                .filter { $0.activityKind == .conditioning || $0.activityKind == .walk }
                .sorted { $0.startedAt > $1.startedAt }.prefix(limit)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let decoder = JSONDecoder()
            let pace = Dictionary(uniqueKeysWithValues: manual.compactMap { session in
                session.paceSecondsPerKilometer.map { (session.id.uuidString, BYOKJSONValue.number($0)) }
            })
            return try BYOKToolExecutionOutcome(
                output: .object([
                    "manual": decoder.decode(BYOKJSONValue.self, from: encoder.encode(Array(manual))),
                    "manual_pace_seconds_per_km_by_id": .object(pace),
                    "imported": decoder.decode(BYOKJSONValue.self, from: encoder.encode(Array(imported))),
                ]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name, title: "Read conditioning sessions", detail: "\(manual.count) manual"
                )
            )
        } catch { return errorOutcome(tool: call.name, message: "Could not read conditioning sessions.") }
    }

    private func deleteCardio(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        do {
            guard
                let id = call.arguments["id"]?.stringValue.flatMap(UUID.init(uuidString:)),
                let session = try await conditioningRepository.remove(id)
            else { return errorOutcome(tool: call.name, message: "Provide a manual conditioning UUID.") }
            onDataChanged()
            return settingChange(call, title: "Removed conditioning session", undo: encodeUndoPayload(
                prefix: "restore_cardio", value: session
            ))
        } catch { return errorOutcome(tool: call.name, message: "Could not remove the session.") }
    }

    func undoConditioning(kind: String, payload: String) async -> Bool? {
        do {
            switch kind {
            case "delete_cardio":
                guard
                    let id = UUID(uuidString: payload),
                    try await conditioningRepository.remove(id) != nil else { return false }
                onDataChanged()
                return true
            case "restore_cardio":
                guard let session: ConditioningSession = decodeUndoPayload(base64: payload)
                else { return false }
                try await conditioningRepository.save(session)
                onDataChanged()
                return true
            default:
                return nil
            }
        } catch { return false }
    }
}
