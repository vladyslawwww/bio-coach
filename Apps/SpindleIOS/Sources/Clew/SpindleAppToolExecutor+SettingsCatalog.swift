import Foundation
import SpindleAnalytics
import SpindleClew
import SpindleDomain

extension SpindleToolCatalog {
    private static let settingsProperties = [
        "provider": prop("string", "openai, anthropic, or gemini. Applies on the next turn."),
        "model": prop("string", "Provider model ID. Empty resets the provider default."),
        "reasoning_effort": prop("string", "auto, low, medium, or high."),
        "proactive_check_in": prop("boolean", "Run a proactive Clew check-in on open."),
        "hidden_patterns": prop(
            "string",
            "Comma-separated pattern IDs from get_deep_analytics not to bring up again, or empty for none."
        ),
        "sensory_safe_mode": prop("boolean", "Enable the app's sensory safe mode."),
        "voice_engine": prop("string", "Clew microphone recognizer: apple (default) or tinyASR."),
        "voice_apple_language": prop(
            "string",
            "BCP 47 language with region for Apple, e.g. uk-UA, or empty for the device language."
        ),
        "voice_languages": prop(
            "string",
            "Comma-separated TinyASR codes the user speaks. Each needs an installed pack (set_voice_pack)."
        ),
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
            "set_voice_pack",
            "Download or delete the on-device TinyASR voice pack that covers a language.",
            props: [
                "language": prop("string", "Language code, e.g. en, uk, pl"),
                "installed": prop("boolean", "True to download, false to delete"),
            ],
            required: ["language", "installed"]
        ),
        tool(
            "set_health_source",
            "Connect or disconnect Apple Health or Fitatu sync. Manage iOS permissions in Health Settings.",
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
                "cadence_days": prop("integer", "Days between check-ins, for example 14 for biweekly."),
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

extension SpindleAppToolExecutor {
    func isAppPreferenceValid(_ key: String, value: BYOKJSONValue) -> Bool {
        if key == "sensory_safe_mode" || key == "proactive_check_in" {
            return value.boolValue != nil
        }
        guard let text = value.stringValue else { return false }
        if key.hasPrefix("voice_") {
            return isVoicePreferenceValid(key, text: text)
        }
        return switch key {
        case "provider": BYOKPlatform(rawValue: text) != nil
        case "reasoning_effort": BYOKReasoningEffort(rawValue: text) != nil
        case "comparison_age_band": text.isEmpty || ReferenceAgeBand(rawValue: text) != nil
        case "comparison_sex_cohort": text.isEmpty || ReferenceSexCohort(rawValue: text) != nil
        case "waist_protocol_reading_id": isValidWaistReadingID(text)
        // Hidden patterns need room for every pair that is compared.
        case "model", "hidden_patterns": text.count <= (key == "model" ? 200 : 2000)
        default: false
        }
    }

    private func isValidWaistReadingID(_ text: String) -> Bool {
        guard !text.isEmpty else { return true }
        let target = text.lowercased()
        return measurements.snapshot.checkIns
            .flatMap(\.readings)
            .contains { $0.kind == .waist && $0.id.uuidString.lowercased() == target }
    }
}
