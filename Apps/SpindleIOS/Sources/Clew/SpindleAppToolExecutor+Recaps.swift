import Foundation
import SpindleAnalytics
import SpindleClew
import SpindleDomain

extension SpindleToolCatalog {
    static let recapTools = [
        tool(
            "get_recaps",
            "Read offline personal recaps for calendar week, month, quarter, year, and earned milestones. "
                + "Only periods and pages backed by real evidence are returned. Patterns are explicitly "
                + "marked as patterns rather than proof of cause.",
            props: [
                "period": prop(
                    "string",
                    "Optional filter: week, month, quarter, year, or milestone. "
                        + "Omit for all available recaps."
                ),
            ]
        ),
    ]
}

extension SpindleAppToolExecutor {
    /// The same pages as on the screen. `get_deep_analytics` also lists the patterns the user hid.
    func personalRecaps() async -> [PersonalRecap] {
        await RecapSource(
            input: routineInput(at: health.now()),
            thresholds: dailyRoutine.archive.config.pillarThresholds,
            bodyGoal: goals.result,
            hiddenPatterns: Set(HiddenPatterns.ids)
        ).recaps()
    }

    func executeRecapTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        guard call.name == "get_recaps" else { return nil }
        await goals.refresh()
        var recaps = await personalRecaps()
        if let filter = call.arguments["period"]?.stringValue?.lowercased(), !filter.isEmpty {
            guard let kind = PersonalRecap.Kind(rawValue: filter) else {
                return BYOKToolExecutionOutcome(
                    output: .object([
                        "error": .string(
                            "Unsupported period '\(filter)'. Use week, month, quarter, year, or milestone."
                        ),
                        "recaps": .array([]),
                    ]),
                    actionRecord: ClewToolActionRecord(
                        toolName: "get_recaps",
                        title: "Read recaps",
                        detail: "Unsupported period"
                    )
                )
            }
            recaps = recaps.filter { $0.kind == kind }
        }
        return BYOKToolExecutionOutcome(
            output: .object([
                "recaps": .array(recaps.map(recapJSON)),
            ]),
            actionRecord: ClewToolActionRecord(
                toolName: "get_recaps",
                title: "Read recaps",
                detail: recaps.isEmpty ? "No recaps with enough evidence yet" : "\(recaps.count) available"
            )
        )
    }

    private func recapJSON(_ recap: PersonalRecap) -> BYOKJSONValue {
        func day(_ date: Date) -> BYOKJSONValue {
            .string(DailyHealthSnapshot.dayIdentifier(for: date, calendar: health.calendar))
        }
        return .object([
            "id": .string(recap.id),
            "kind": .string(recap.kind.rawValue),
            "title": .string(recap.title),
            "period_label": .string(recap.periodLabel),
            "start_date": day(recap.startDate),
            "end_date": day(recap.endDate),
            "pages": .array(recap.pages.map(recapPageJSON)),
        ])
    }

    private func recapPageJSON(_ page: PersonalRecap.Page) -> BYOKJSONValue {
        .object([
            "id": .string(page.id),
            "eyebrow": .string(page.eyebrow),
            "headline": .string(page.headline),
            "detail": .string(page.detail),
            "pillar": page.pillar.map { .string($0.rawValue) } ?? .null,
            "is_pattern": .bool(page.isPattern),
            "facts": .array(page.facts.map(BYOKJSONValue.string)),
            "bars": .array(page.bars.map { bar in
                .object([
                    "label": .string(bar.label),
                    "value": .string(bar.valueText),
                    "fill": .number(bar.fill),
                    "pillar": .string(bar.pillar.rawValue),
                ])
            }),
        ])
    }
}
