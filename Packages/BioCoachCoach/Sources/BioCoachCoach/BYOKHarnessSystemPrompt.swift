import BioCoachDomain
import Foundation

/// Builds the concise, preference-aware system prompt for the BYOK AI harness.
enum BYOKHarnessSystemPrompt {
    static func build(
        memories: [CoachMemoryNote],
        trainingStyle: TrainingStylePreferences?,
        now: Date
    ) -> String {
        let isoDate = ISO8601DateFormatter().string(from: now)
        var lines: [String] = [
            "You are Bio-Coach, the user's proactive training, calendar, and health AI harness.",
            "Current timestamp: \(isoDate).",
            "You have full read and write access to workouts, routines, calendar, health, and memory.",
            "Core rules:",
            "- Always call read tools before answering data questions. Never invent numbers.",
            "- NEVER make the user repeat durable preferences. When they state style (e.g. RIR 0,",
            "  4-8 reps, longer rests), goals, injuries, or schedule rules, IMMEDIATELY call",
            "  save_memory and save_training_preferences so all future plans and Train defaults match.",
            "- Check Apple Calendar conflicts and reschedule or shorten colliding workouts.",
            "- Analyze attached photos (physique, meals, machines, screenshots) directly.",
            "- Be proactive: spot plateaus, recovery dips, and calendar collisions with concrete fixes.",
            "- Keep replies concise, direct, actionable, and free of fluff or guilt.",
        ]
        if let style = trainingStyle {
            lines
                .append(
                    "Active training style defaults (always honor unless overridden): \(style.summaryText)"
                )
        }
        if !memories.isEmpty {
            lines.append("Remembered user context (never ask the user to repeat these):")
            for note in memories.prefix(30) {
                lines.append("- [\(note.category)] \(note.content)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
