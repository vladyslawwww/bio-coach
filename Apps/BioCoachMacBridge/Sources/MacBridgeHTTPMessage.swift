import Foundation

struct MacBridgeHTTPMessage {
    static let maxBytes = 8192
    let path: String
    let authorization: String?
    let body: Data

    static func parse(_ data: Data) throws -> Self? {
        guard data.count <= maxBytes else { throw MalformedRequest.invalid }
        guard let boundary = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard let header = String(data: data[..<boundary.lowerBound], encoding: .ascii) else {
            throw MalformedRequest.invalid
        }
        let lines = header.components(separatedBy: "\r\n")
        let path = try requestPath(lines.first)
        let fields = try headers(lines.dropFirst())
        let bodyLength = try contentLength(fields)
        let body = data[boundary.upperBound...]
        guard body.count >= bodyLength else { return nil }
        guard body.count == bodyLength else { throw MalformedRequest.invalid }
        return Self(path: path, authorization: fields["authorization"], body: Data(body))
    }

    static func response(statusCode: Int, body: Data = Data()) -> Data {
        let header = """
        HTTP/1.1 \(statusCode) \r
        Connection: close\r
        Cache-Control: no-store\r
        Content-Type: application/json\r
        """
        let lengthHeader = statusCode == 204 ? "" : "Content-Length: \(body.count)\r\n"
        var response = Data("\(header)\n\(lengthHeader)\r\n".utf8)
        response.append(body)
        return response
    }

    private static func requestPath(_ line: String?) throws -> String {
        guard
            let parts = line?.split(separator: " ", omittingEmptySubsequences: false),
            parts.count == 3, parts[0] == "POST", parts[2] == "HTTP/1.1"
        else {
            throw MalformedRequest.invalid
        }
        return String(parts[1])
    }

    private static func headers(_ lines: ArraySlice<String>) throws -> [String: String] {
        let singleValueHeaders = ["authorization", "content-length", "transfer-encoding"]
        var values: [String: String] = [:]
        for line in lines {
            let pair = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2, let key = pair.first?.lowercased() else { throw MalformedRequest.invalid }
            guard singleValueHeaders.contains(key) else { continue }
            guard values[key] == nil else { throw MalformedRequest.invalid }
            values[key] = pair[1].trimmingCharacters(in: .whitespaces)
        }
        return values
    }

    private static func contentLength(_ fields: [String: String]) throws -> Int {
        guard
            fields["transfer-encoding"] == nil,
            let length = Int(fields["content-length"] ?? "0"),
            (0 ... 1024).contains(length) else { throw MalformedRequest.invalid }
        return length
    }

    private enum MalformedRequest: Error {
        case invalid
    }
}
