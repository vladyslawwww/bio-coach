import Foundation

enum FitatuCSVNumberParser {
    static func parseNonNegative(
        _ raw: String,
        fieldName: String
    ) -> Result<Double, FitatuCSVRejectionReason> {
        let trimmed = raw
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.invalidNumber(field: fieldName, value: trimmed))
        }

        if trimmed.hasPrefix("-") {
            let unsigned = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
            let isNumeric = normalizeUnsigned(unsigned) != nil
            return .failure(
                isNumeric
                    ? .negativeValue(field: fieldName, value: trimmed)
                    : .invalidNumber(field: fieldName, value: trimmed)
            )
        }

        guard
            let normalized = normalizeUnsigned(trimmed),
            let value = Double(normalized),
            value.isFinite,
            (0 ... 1_000_000_000).contains(value)
        else {
            return .failure(.invalidNumber(field: fieldName, value: trimmed))
        }
        return .success(value)
    }

    static func parsePositiveOptional(
        _ raw: String,
        fieldName: String
    ) -> Result<Double?, FitatuCSVRejectionReason> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .success(nil)
        }
        return parseNonNegative(trimmed, fieldName: fieldName).flatMap { value in
            value >= 1
                ? .success(value)
                : .failure(.invalidNumber(field: fieldName, value: trimmed))
        }
    }

    static func isAsciiDigits(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 48 && scalar.value <= 57
        }
    }

    private static func normalizeUnsigned(_ text: String) -> String? {
        guard let compact = stripGroupedSpaces(text) else {
            return nil
        }
        if compact.contains("."), compact.contains(",") {
            return normalizeMixedSeparators(compact)
        }
        if compact.contains(",") {
            return matches(compact, #"^\d+,\d+$"#) ? compact.replacingOccurrences(of: ",", with: ".") : nil
        }
        if compact.contains(".") {
            return matches(compact, #"^\d+\.\d+$"#) ? compact : nil
        }
        return isAsciiDigits(compact) ? compact : nil
    }

    private static func stripGroupedSpaces(_ text: String) -> String? {
        guard text.contains(" ") else {
            return text
        }
        guard matches(text, #"^\d{1,3}( \d{3})+([.,]\d+)?$"#) else {
            return nil
        }
        return text.replacingOccurrences(of: " ", with: "")
    }

    private static func normalizeMixedSeparators(_ compact: String) -> String? {
        if matches(compact, #"^\d{1,3}(,\d{3})+\.\d+$"#) {
            return compact.replacingOccurrences(of: ",", with: "")
        }
        if matches(compact, #"^\d{1,3}(\.\d{3})+,\d+$"#) {
            return compact
                .replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: ",", with: ".")
        }
        return nil
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
