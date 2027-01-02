import Foundation
import SpindleClew
import SpindleDomain
import SpindleSync

extension SpindleAppToolExecutor {
    func readAppSettings(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        var settings = appPreferenceValues()
        settings["routine_reminders_enabled"] = .bool(UserDefaults.standard.bool(
            forKey: RoutineReminderScheduler.enabledKey
        ))
        settings["apple_health_connected"] = .bool(health.sourceConnections.isConnected(.appleHealth))
        settings["fitatu_connected"] = .bool(health.sourceConnections.isConnected(.fitatu))
        settings["voice_packs_installed"] = .array(voice.installedPacks.map { .string($0.id) })
        settings["clew_check_in_at"] = ClewFollowUp.due.map { .string($0.ISO8601Format()) } ?? .null
        if let schedule = measurements.snapshot.schedule {
            settings["measurement_schedule"] = .object([
                "weekdays": .array(schedule.weekdays.sorted().map { .number(Double($0)) }),
                "minute_of_day": .number(Double(schedule.minuteOfDay)),
                "cadence_days": schedule.cadenceDays.map { .number(Double($0)) } ?? .null,
                "include_progress_photo": .bool(schedule.includesProgressPhoto),
            ])
        } else {
            settings["measurement_schedule"] = .null
        }
        return BYOKToolExecutionOutcome(
            output: .object(settings),
            actionRecord: ClewToolActionRecord(toolName: call.name, title: "Read app settings", detail: "")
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
        settings["hidden_patterns"] = .string(HiddenPatterns.ids.joined(separator: ","))
        settings["voice_engine"] = .string(voice.engine.rawValue)
        settings["voice_apple_language"] = .string(voice.appleLanguage)
        settings["voice_languages"] = .string(voice.spokenLanguages.joined(separator: ","))
        if let clewStore {
            settings["provider"] = .string(clewStore.platform.rawValue)
            settings["model"] = .string(clewStore.model)
            settings["reasoning_effort"] = .string(clewStore.reasoningEffort.rawValue)
            settings["proactive_check_in"] = .bool(clewStore.proactiveAutoCheckIn)
        }
        return settings
    }

    func writeAppSettings(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let previous = appPreferenceValues()
        if call.arguments["voice_apple_language"] != nil {
            await voice.loadAppleLanguages()
        }
        guard
            !call.arguments.isEmpty,
            call.arguments.allSatisfy({ key, value in
                previous[key] != nil && isAppPreferenceValid(key, value: value)
            })
        else { return errorOutcome(tool: call.name, message: "Provide valid app setting names and values.") }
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

    func applyAppPreferences(_ values: [String: BYOKJSONValue]) async {
        await applyClewPreferences(values)
        applyDefaultPreferences(values)
        voice.apply(
            engine: values["voice_engine"]?.stringValue,
            appleLanguage: values["voice_apple_language"]?.stringValue,
            languages: values["voice_languages"]?.stringValue
        )
    }

    private func applyClewPreferences(_ values: [String: BYOKJSONValue]) async {
        guard let clewStore else { return }
        if
            let provider = values["provider"]?.stringValue.flatMap(BYOKPlatform.init(rawValue:)),
            provider != clewStore.platform
        {
            await clewStore.selectPlatform(provider)
        }
        if let model = values["model"]?.stringValue {
            clewStore.saveModel(model)
        }
        if
            let effort = values["reasoning_effort"]?.stringValue
                .flatMap(BYOKReasoningEffort.init(rawValue:))
        {
            clewStore.saveReasoningEffort(effort)
        }
        if let proactive = values["proactive_check_in"]?.boolValue {
            clewStore.setProactiveAutoCheckIn(proactive)
        }
    }

    private func applyDefaultPreferences(_ values: [String: BYOKJSONValue]) {
        let defaults = UserDefaults.standard
        if let hidden = values["hidden_patterns"]?.stringValue {
            HiddenPatterns.ids = hidden.split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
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
            actionRecord: ClewToolActionRecord(
                toolName: call.name, title: title, detail: "", isMutation: true, undoPayload: undo
            )
        )
    }
}
