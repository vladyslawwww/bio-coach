import Foundation

public enum MacBridgeError: Error, Equatable {
    case invalidPairing
    case unauthorized
    case unavailable
}

struct MacBridgePairing: Codable, Sendable {
    let endpoint: URL
    let token: String

    init(endpoint: String, token: String) throws {
        guard
            let url = Self.httpsOrigin(endpoint),
            Self.isValidToken(token) else { throw MacBridgeError.invalidPairing }
        self.endpoint = url
        self.token = token
    }

    static func isValidToken(_ token: String) -> Bool {
        token.utf8.count == 64 && token.utf8
            .allSatisfy { (48 ... 57).contains($0) || (97 ... 102).contains($0) }
    }

    private static func httpsOrigin(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let dnsLabels = #"(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+"#
        let suffix = #"[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?(?::[0-9]{1,5})?/?$"#
        let dnsOrigin = "(?i)^https://\(dnsLabels)\(suffix)"
        guard
            text.utf8.count <= 300, text.range(of: dnsOrigin, options: .regularExpression) != nil,
            var parts = URLComponents(string: text) else { return nil }
        if let port = parts.port, !(1 ... 65535).contains(port) {
            return nil
        }
        parts.scheme = "https"
        parts.host = parts.host?.lowercased()
        parts.path = ""
        return parts.url
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let endpoint = try values.decode(String.self, forKey: .endpoint)
        let token = try values.decode(String.self, forKey: .token)
        try self.init(endpoint: endpoint, token: token)
    }
}

enum MacBridgeRoute: String {
    case pair
    case coach
}
