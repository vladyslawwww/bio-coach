/// Tells the model which native components it can draw in chat and when they beat plain words.
///
/// The signatures mirror the `@OpenUIComponent` types in the iOS app. `CoachComponentPromptTests`
/// fails when the two differ.
enum CoachComponentPrompt {
    static let signatures = [
        "Stack(children: any[])",
        "Stats(items: Stat[])",
        "Stat(label: string, value: string, note?: string)",
        "TrendChart(title: string, unit: string, dates: string[], values: number[], pillar?: Pillar)",
        "BarChart(title: string, unit: string, labels: string[], values: number[], pillar?: Pillar)",
        "Steps(title: string, items: Step[])",
        "Step(title: string, detail?: string)",
        "Replies(options: string[])",
    ]

    static let lines = [
        "Native components: when a trend, comparison, set of key numbers, or plan is clearer seen,",
        "add one block fenced with ```openui and ``` on their own lines. Otherwise use plain words.",
        "- Always write the main point as a sentence outside the block. The block supports it.",
        "- At most one block per reply and one chart per block. Use only numbers from tool results.",
        "- Each line is `name = Component(...)` with arguments in the order shown. Skip optional ones at",
        "  the end or pass null. Start with `root = Stack([...])`. Components:",
    ] + signatures.map { "  \($0)" } + [
        "- Pillar is \"physique\", \"longevity\", \"strength\", \"consistency\", or \"readiness\".",
        "- TrendChart: a YYYY-MM-DD date per value, never null. BarChart: 2 to 8 labels, none below 0.",
        "- Replies: 1 to 3 short messages the user might send next, best first. A tap sends that exact text.",
        "  Skip Replies when you call ask_user.",
        "- Components never change data. Use tools for changes.",
        "Example:",
        "```openui",
        "root = Stack([chart, next])",
        "chart = TrendChart(\"Weight\", \"kg\", [\"2026-01-05\", \"2026-01-12\"], [82, 81], \"physique\")",
        "next = Replies([\"Compare with my calories\"])",
        "```",
    ]
}
