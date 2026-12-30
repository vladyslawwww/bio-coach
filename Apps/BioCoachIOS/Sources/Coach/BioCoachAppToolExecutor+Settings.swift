import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

extension BioCoachToolCatalog {
    private static let settingsProperties = [
        "provider": prop("string", "openai, anthropic, or gemini. Applies on the next turn."),
        "model": prop("string", "Provider model ID. Empty resets the provider default."),
        "reasoning_effort": prop("string", "auto, low, medium, or high."),
        "proactive_check_in": prop("boolean", "Run a proactive Coach check-in on open."),
        "sensory_safe_mode": prop("boolean", "Enable the app's sensory safe mode."),
        "comparison_age_band": prop(
            "string",
            "age20To29, age30To39, age40To49, age50To59, age60To69, age70Plus, or empty to clear."
        ),
        "comparison_sex_cohort": prop("string", "male, female, or empty to clear."),
        "waist_protocol_reading_id": prop(
            "string",
            "A waist reading UUID confirmed by the user to use the NHANES method, or empty to clear."
        ),
    ]

    static let appSettingsTools = [
        tool(
            "get_app_settings",
            "Read provider, model, reasoning effort, proactive check-in, sensory mode, and health settings.",
            props: [:]
        ),
        tool(
            "update_app_settings",
            "Change one or more app preferences. Omitted fields keep their values.",
            props: settingsProperties
        ),
        tool(
            "request_data_access",
            "Request iOS permission for more Apple Health categories, clinical records, or Apple Calendar.",
            props: ["source": prop("string", "appleHealth, clinicalRecords, or calendar")],
            required: ["source"]
        ),
        tool(
            "set_health_source",
            "Connect or disconnect Apple Health or Fitatu sync. iOS prompts for permission when required.",
            props: [
                "source": prop("string", "appleHealth or fitatu"),
                "connected": prop("boolean", "Whether this source should sync"),
            ],
            required: ["source", "connected"]
        ),
        tool(
            "set_measurement_schedule",
            "Set or clear the measurement check-in schedule, including the progress photo prompt.",
            props: [
                "weekdays": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("integer")]),
                    "description": .string("Calendar weekdays, 1 for Sunday through 7 for Saturday."),
                ]),
                "minute_of_day": prop("integer", "Local minute of day from 0 through 1439."),
                "include_progress_photo": prop(
                    "boolean",
                    "Prompt for a progress photo at each scheduled check-in."
                ),
                "clear": prop("boolean", "Clear the existing schedule."),
            ]
        ),
    ]
}

enum WaistComparisonPreference {
    static let ageBandKey = "analytics.population.ageBand"
    static let sexCohortKey = "analytics.population.sexCohort"
    static let readingIDKey = "analytics.population.waistProtocolReadingID"
}

extension BioCoachAppToolExecutor {
    func readAppSettings(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        var settings = appPreferenceValues()
        settings["apple_health_connected"] = .bool(health.sourceConnections.isConnected(.appleHealth))
        settings["fitatu_connected"] = .bool(health.sourceConnections.isConnected(.fitatu))
        settings["coach_check_in_at"] = CoachFollowUp.due.map { .string($0.ISO8601Format()) } ?? .null
        if let schedule = measurements.snapshot.schedule {
            settings["measurement_schedule"] = .object([
                "weekdays": .array(schedule.weekdays.sorted().map { .number(Double($0)) }),
                "minute_of_day": .number(Double(schedule.minuteOfDay)),
                "include_progress_photo": .bool(schedule.includesProgressPhoto),
            ])
        } else {
            settings["measurement_schedule"] = .null
        }
        return BYOKToolExecutionOutcome(
            output: .object(settings),
            actionRecord: CoachToolActionRecord(toolName: call.name, title: "Read app settings", detail: "")
        )
    }

    private func appPreferenceValues() -> [String: BYOKJSONValue] {
        let defaults = UserDefaults.standard
        var settings: [String: BYOKJSONValue] = [
            "sensory_safe_mode": .bool(defaults.bool(forKey: SensorySafePreference.storageKey)),
            "comparison_age_band": .string(defaults
                .string(forKey: WaistComparisonPreference.ageBandKey) ?? ""),
            "comparison_sex_cohort": .string(defaults
                .string(forKey: WaistComparisonPreference.sexCohortKey) ?? ""),
            "waist_protocol_reading_id": .string(defaults
                .string(forKey: WaistComparisonPreference.readingIDKey) ?? ""),
        ]
        if let coachStore {
            settings["provider"] = .string(coachStore.platform.rawValue)
            settings["model"] = .string(coachStore.model)
            settings["reasoning_effort"] = .string(coachStore.reasoningEffort.rawValue)
            settings["proactive_check_in"] = .bool(coachStore.proactiveAutoCheckIn)
        }
        return settings
    }

    func writeAppSettings(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let previous = appPreferenceValues()
        guard
            !call.arguments.isEmpty,
            call.arguments.allSatisfy({ key, value in
                previous[key] != nil && isAppPreferenceValid(key, value: value)
            })
        else { return errorOutcome(tool: call.name, message: "Provide valid app setting names and values.") }
        if
            let provider = call.arguments["provider"]?.stringValue,
            provider != coachStore?.platform.rawValue,
            await !approve("Switch the AI provider to \(provider) for future Coach messages?")
        {
            return errorOutcome(tool: call.name, message: "Provider change was declined. Do not retry.")
        }
        await applyAppPreferences(call.arguments)
        let undo = previous.filter {
            call.arguments[$0.key] != nil || ($0.key == "model" && call.arguments["provider"] != nil)
        }
        return settingChange(
            call,
            title: "Updated app preferences",
            undo: encodeUndoPayload(prefix: "restore_app_preferences", value: undo)
        )
    }

    private func isAppPreferenceValid(_ key: String, value: BYOKJSONValue) -> Bool {
        switch key {
        case "sensory_safe_mode", "proactive_check_in": return value.boolValue != nil
        default: break
        }
        guard let text = value.stringValue else { return false }
        return switch key {
        case "provider": BYOKPlatform(rawValue: text) != nil
        case "reasoning_effort": BYOKReasoningEffort(rawValue: text) != nil
        case "comparison_age_band": text.isEmpty || ReferenceAgeBand(rawValue: text) != nil
        case "comparison_sex_cohort": text.isEmpty || ReferenceSexCohort(rawValue: text) != nil
        case "waist_protocol_reading_id": text.isEmpty || measurements.snapshot.checkIns
            .flatMap(\.readings)
            .contains { $0.kind == .waist && $0.id.uuidString.lowercased() == text.lowercased() }
        case "model": text.count <= 200
        default: false
        }
    }

    func applyAppPreferences(_ values: [String: BYOKJSONValue]) async {
        if let coachStore {
            if
                let provider = values["provider"]?.stringValue.flatMap(BYOKPlatform.init(rawValue:)),
                provider != coachStore.platform
            {
                await coachStore.selectPlatform(provider)
            }
            if let model = values["model"]?.stringValue {
                coachStore.saveModel(model)
            }
            if
                let effort = values["reasoning_effort"]?.stringValue
                    .flatMap(BYOKReasoningEffort.init(rawValue:))
            {
                coachStore.saveReasoningEffort(effort)
            }
            if let proactive = values["proactive_check_in"]?.boolValue {
                coachStore.setProactiveAutoCheckIn(proactive)
            }
        }
        let defaults = UserDefaults.standard
        if let sensory = values["sensory_safe_mode"]?.boolValue {
            defaults.set(sensory, forKey: SensorySafePreference.storageKey)
        }
        if let band = values["comparison_age_band"]?.stringValue {
            defaults.set(band, forKey: WaistComparisonPreference.ageBandKey)
        }
        if let cohort = values["comparison_sex_cohort"]?.stringValue {
            defaults.set(cohort, forKey: WaistComparisonPreference.sexCohortKey)
        }
        if let id = values["waist_protocol_reading_id"]?.stringValue {
            defaults.set(id.uppercased(), forKey: WaistComparisonPreference.readingIDKey)
        }
    }

    func settingChange(_ call: BYOKToolCall, title: String, undo: String?) -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name, title: title, detail: "", isMutation: true, undoPayload: undo
            )
        )
    }
}
