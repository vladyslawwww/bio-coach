public import BioCoachDomain
public import Foundation

public struct CoachIntakeParseResult: Equatable, Sendable {
    public let handled: Bool
    public let waterBottleCount: Int
    public let customWaterAmountMillilitres: Int?
    public let supplementScheduleID: UUID?
    public let loggedAt: Date
    public let clarification: String?
    public let dateNeedsClarification: Bool

    public init(
        handled: Bool,
        waterBottleCount: Int,
        customWaterAmountMillilitres: Int?,
        supplementScheduleID: UUID?,
        loggedAt: Date,
        clarification: String?,
        dateNeedsClarification: Bool = false
    ) {
        self.handled = handled
        self.waterBottleCount = waterBottleCount
        self.customWaterAmountMillilitres = customWaterAmountMillilitres
        self.supplementScheduleID = supplementScheduleID
        self.loggedAt = loggedAt
        self.clarification = clarification
        self.dateNeedsClarification = dateNeedsClarification
    }
}

/// Parses only explicit local intake reports. It does not infer or recommend amounts.
public enum CoachIntakeParser {
    private struct IntakeContext {
        let text: String
        let waterMention: Bool
        let bottleMention: Bool
        let supplementMention: Bool
        let scheduleMention: Bool
        let waterRoutine: WaterRoutine?
        let supplementSchedule: SupplementSchedule?
        let locale: Locale
        let now: Date

        var isHandled: Bool {
            waterMention || bottleMention || supplementMention || scheduleMention
        }
    }

    public static func parse(
        _ message: String,
        waterRoutine: WaterRoutine?,
        supplementSchedule: SupplementSchedule?,
        locale: Locale = .current,
        now: Date
    ) -> CoachIntakeParseResult {
        let normalized = message.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
        let mentionsSchedule = supplementSchedule.map {
            containsConfiguredName($0.name, in: normalized, locale: locale)
        } ?? false
        let supplementMention = containsAny(normalized, values: ["supplement", "integratore", "integratori"])
            || containsPotentialSupplementAction(in: normalized)
        let context = IntakeContext(
            text: normalized,
            waterMention: containsAny(normalized, values: ["water", "acqua"]),
            bottleMention: containsAny(normalized, values: ["bottle", "bottles", "borraccia", "borracce"]),
            supplementMention: supplementMention,
            scheduleMention: mentionsSchedule,
            waterRoutine: waterRoutine,
            supplementSchedule: supplementSchedule,
            locale: locale,
            now: now
        )
        return context.isHandled ? parseHandledMessage(context) : unhandledResult(at: now)
    }

    private static func unhandledResult(at now: Date) -> CoachIntakeParseResult {
        CoachIntakeParseResult(
            handled: false,
            waterBottleCount: 0,
            customWaterAmountMillilitres: nil,
            supplementScheduleID: nil,
            loggedAt: now,
            clarification: nil
        )
    }

    private static func parseHandledMessage(_ context: IntakeContext) -> CoachIntakeParseResult {
        var questions: [String] = []
        let dateResult = parsedDate(in: context.text, locale: context.locale, now: context.now)
        if dateResult.needsClarification {
            questions.append("Which date should I use?")
        }

        let water = parseWater(
            in: context.text,
            waterMention: context.waterMention,
            bottleMention: context.bottleMention,
            waterRoutine: context.waterRoutine,
            locale: context.locale
        )
        if let clarification = water.clarification {
            questions.append(clarification)
        }
        let scheduleID = parsedSupplementID(
            wasNamed: context.scheduleMention,
            wasMentioned: context.supplementMention,
            schedule: context.supplementSchedule
        )
        if scheduleID.needsClarification {
            questions.append("Which scheduled supplement did you take?")
        }

        return CoachIntakeParseResult(
            handled: true,
            waterBottleCount: water.count,
            customWaterAmountMillilitres: water.amount,
            supplementScheduleID: scheduleID.id,
            loggedAt: dateResult.date,
            clarification: questions.isEmpty ? nil : questions.joined(separator: " "),
            dateNeedsClarification: dateResult.needsClarification
        )
    }

    private static func parsedSupplementID(
        wasNamed: Bool,
        wasMentioned: Bool,
        schedule: SupplementSchedule?
    ) -> (id: UUID?, needsClarification: Bool) {
        if wasNamed {
            return (schedule?.id, schedule == nil)
        }
        return (nil, wasMentioned)
    }
}
