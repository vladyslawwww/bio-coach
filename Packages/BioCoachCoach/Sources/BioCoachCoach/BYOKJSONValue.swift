import Foundation

/// Strictly typed, Swift 6 Sendable JSON value used for BYOK tool schemas, arguments, and outputs.
public enum BYOKJSONValue: Codable, Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: Self])
    case array([Self])
    case null

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
            return
        }
        if let value = Self.decodePrimitive(from: container) ?? Self.decodeCollection(from: container) {
            self = value
            return
        }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
    }

    private static func decodePrimitive(from container: any SingleValueDecodingContainer) -> Self? {
        do { return try .bool(container.decode(Bool.self)) } catch {}
        do { return try .number(container.decode(Double.self)) } catch {}
        do { return try .string(container.decode(String.self)) } catch {}
        return nil
    }

    private static func decodeCollection(from container: any SingleValueDecodingContainer) -> Self? {
        do { return try .array(container.decode([Self].self)) } catch {}
        do { return try .object(container.decode([String: Self].self)) } catch {}
        return nil
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(value): try container.encode(value)
        case let .number(value): try container.encode(value)
        case let .bool(value): try container.encode(value)
        case let .object(value): try container.encode(value)
        case let .array(value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}
