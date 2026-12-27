import BioCoachDomain
import Foundation

enum PublicDirectoryEvidenceAssessor {
    static func assess(
        body: Data,
        contentType: String?,
        venueName: String,
        membershipName: String
    ) throws -> (eligibility: VenueMembershipEligibility, excerpt: String) {
        guard let source = String(bytes: body, encoding: .utf8) else {
            throw PublicDirectoryReadError.unreadableContent
        }
        let blocks = textBlocks(from: source, isHTML: contentType?.lowercased().contains("text/html") == true)
        guard !blocks.isEmpty else { throw PublicDirectoryReadError.unreadableContent }

        let venue = normalized(venueName)
        let membership = normalized(membershipName)
        var claimSentences: [String] = []
        for index in blocks.indices where containsPhrase(normalized(blocks[index]), phrase: membership) {
            let block = blocks[index]
            let hasVenue = containsPhrase(normalized(block), phrase: venue)
            let hasVenueHeading = index > 0 && containsPhrase(normalized(blocks[index - 1]), phrase: venue)
            if hasVenue || hasVenueHeading {
                claimSentences.append(contentsOf: sentences(in: block).filter {
                    containsPhrase(normalized($0), phrase: membership)
                })
            }
        }
        guard !claimSentences.isEmpty else { return (.uncertain, String(blocks[0].prefix(320))) }

        let claims = claimSentences.joined(separator: " ")
        let hasNegative = containsAny(
            in: claims,
            patterns: [
                #"\b(?:not|no longer|never)\s+(?:accepted|eligible|valid|included|supported|available)\b"#,
                #"\bisn't\s+(?:accepted|eligible|valid|included|supported|available)\b"#,
                #"\bno\s+(?:access|entry|admission)\b"#,
                #"\b(?:does not|doesn't|do not|don't)\s+accept\b"#,
                #"\b(?:excluded|unsupported|not permitted|not recognized)\b"#,
            ]
        )
        let hasPositive = containsAny(
            in: claims,
            patterns: [
                #"\b(?:accepted|eligible|valid|included|supported|recognized|permitted)\b"#,
                #"\b(?:access|entry|admission)\s+(?:is\s+)?(?:included|available|permitted)\b"#,
            ]
        )
        let eligibility: VenueMembershipEligibility = switch (hasPositive, hasNegative) {
        case (true, false): .eligible
        case (false, true): .ineligible
        default: .uncertain
        }
        return (eligibility, String(claimSentences.joined(separator: " ").prefix(600)))
    }

    private static func textBlocks(from source: String, isHTML: Bool) -> [String] {
        let visibleText: String
        if isHTML {
            let withoutComments = source.replacingOccurrences(
                of: #"(?s)<!--.*?-->"#,
                with: " ",
                options: .regularExpression
            )
            let withoutExecutableContent = withoutComments.replacingOccurrences(
                of: #"(?is)<(script|style|noscript|svg)[^>]*>.*?</\1\s*>"#,
                with: " ",
                options: .regularExpression
            )
            let withBoundaries = withoutExecutableContent.replacingOccurrences(
                of: #"(?i)</?(p|div|li|h[1-6]|tr|br|section|article|dt|dd)[^>]*>"#,
                with: "\n",
                options: .regularExpression
            )
            visibleText = withBoundaries.replacingOccurrences(
                of: #"<[^>]{0,512}>"#,
                with: " ",
                options: .regularExpression
            )
        } else {
            visibleText = source
        }
        return visibleText
            .components(separatedBy: .newlines)
            .map { decodeEntities(in: $0).split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
    }

    private static func decodeEntities(in value: String) -> String {
        let replacements = [
            "&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
            "&nbsp;": " ", "&lt;": "<", "&gt;": ">",
        ]
        return replacements.reduce(value) { text, pair in
            text.replacingOccurrences(of: pair.key, with: pair.value, options: .caseInsensitive)
        }
    }

    private static func containsAny(in text: String, patterns: [String]) -> Bool {
        patterns.contains { pattern in
            text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    private static func sentences(in block: String) -> [String] {
        block.replacingOccurrences(
            of: #"(?<=[.!?])\s+"#,
            with: "\n",
            options: .regularExpression
        )
        .components(separatedBy: .newlines)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    }

    private static func normalized(_ value: String) -> String {
        value.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        .joined(separator: " ")
    }

    private static func containsPhrase(_ text: String, phrase: String) -> Bool {
        " \(text) ".contains(" \(phrase) ")
    }
}
