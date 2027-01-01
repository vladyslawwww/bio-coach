import Foundation

public extension BYOKJSONValue {
    var stringValue: String? {
        if case let .string(value) = self {
            return value
        }
        return nil
    }

    var doubleValue: Double? {
        if case let .number(value) = self {
            return value
        }
        if case let .string(text) = self {
            return Double(text)
        }
        return nil
    }

    var intValue: Int? {
        guard let value = doubleValue, value.isFinite else { return nil }
        let rounded = value.rounded()
        guard rounded >= Double(Int.min), rounded < Double(Int.max) else { return nil }
        return Int(exactly: rounded)
    }

    var boolValue: Bool? {
        if case let .bool(value) = self {
            return value
        }
        return nil
    }

    var arrayValue: [Self]? {
        if case let .array(value) = self {
            return value
        }
        return nil
    }

    var objectValue: [String: Self]? {
        if case let .object(value) = self {
            return value
        }
        return nil
    }

    func jsonString() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        do {
            let data = try encoder.encode(self)
            return String(data: data, encoding: .utf8) ?? "{}"
        } catch {
            return "{}"
        }
    }
}
