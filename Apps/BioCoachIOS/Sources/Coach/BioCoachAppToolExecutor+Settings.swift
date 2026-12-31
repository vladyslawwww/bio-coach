import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

extension BioCoachAppToolExecutor {
    func readAppSettings(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        var settings = appPreferenceValues()
        settings["apple_health_connected"] = .bool(health.sourceConnections.isConnected(.appleHealth))
        settings["fitatu_connected"] = .bool(health.sourceConnections.isConnected(.fitatu))
        settings["voice_packs_installed"] = .array(voice.installedPacks.map { .string($0.id) })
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
        settings["voice_engine"] = .string(voice.engine.rawValue)
        settings["voice_apple_language"] = .string(voice.appleLanguage)
        settings["voice_languages"] = .string(voice.spokenLanguages.joined(separator: ","))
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
        if call.arguments["voice_apple_language"] != nil {
            await voice.loadAppleLanguages()
        }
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

    func applyAppPreferences(_ values: [String: BYOKJSONValue]) async {
        await applyCoachPreferences(values)
        applyDefaultPreferences(values)
        voice.apply(
            engine: values["voice_engine"]?.stringValue,
            appleLanguage: values["voice_apple_language"]?.stringValue,
            languages: values["voice_languages"]?.stringValue
        )
    }

    private func applyCoachPreferences(_ values: [String: BYOKJSONValue]) async {
        guard let coachStore else { return }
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

    private func applyDefaultPreferences(_ values: [String: BYOKJSONValue]) {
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
