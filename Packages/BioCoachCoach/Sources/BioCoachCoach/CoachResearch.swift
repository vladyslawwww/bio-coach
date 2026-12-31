import Foundation

public enum CoachCalculation {
    public static func evaluate(_ operation: String, _ lhs: Double, _ rhs: Double) -> Double? {
        guard lhs.isFinite, rhs.isFinite else { return nil }
        let value: Double
        switch operation {
        case "add": value = lhs + rhs
        case "subtract": value = lhs - rhs
        case "multiply": value = lhs * rhs
        case "divide" where rhs != 0: value = lhs / rhs
        case "percent_change" where lhs > 0: value = (rhs - lhs) / lhs * 100
        default: return nil
        }
        return value.isFinite ? value : nil
    }

    public static func summarize(_ values: [Double]) -> [String: Double]? {
        guard (1 ... 1000).contains(values.count), values.allSatisfy(\.isFinite) else { return nil }
        let sorted = values.sorted()
        let count = Double(values.count)
        guard let minimum = sorted.first, let maximum = sorted.last else { return nil }
        let mean = values.reduce(0) { $0 + $1 / count }
        let middle = sorted.count / 2
        let median = sorted.count.isMultiple(of: 2)
            ? sorted[middle - 1] / 2 + sorted[middle] / 2
            : sorted[middle]
        let deviation = values.reduce(0) { hypot($0, ($1 - mean) / count.squareRoot()) }
        var result = [
            "count": count, "mean": mean, "median": median, "min": minimum, "max": maximum,
            "sum": mean * count, "population_standard_deviation": deviation,
        ].filter(\.value.isFinite)
        if let first = values.first, let last = values.last {
            result["percent_change"] = evaluate("percent_change", first, last)
        }
        return result
    }
}

public enum CoachResearch {
    public struct Page: Decodable, Sendable {
        private struct Thumbnail: Decodable { let source: String }
        private let thumbnail: Thumbnail?
        private let pageid: Int
        public let title: String
        public let extract: String?
        public var source: String {
            "https://en.wikipedia.org/?curid=\(pageid)"
        }

        public var image: String? {
            guard
                let image = thumbnail?.source, image.hasPrefix("https://upload.wikimedia.org/wikipedia/"),
                URL(string: image)?.host == "upload.wikimedia.org" else { return nil }
            return image
        }
    }

    private struct Response: Decodable {
        struct Query: Decodable { let pages: [Page]? }
        let query: Query?
        let error: APIError?
        struct APIError: Decodable { let code: String }
    }

    public static func search(
        _ query: String,
        transport: any PublicDirectoryHTTPTransport = URLSessionPublicDirectoryTransport()
    ) async throws -> [Page] {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "en.wikipedia.org"
        components.path = "/w/api.php"
        let params = [
            "action": "query", "format": "json", "formatversion": "2", "generator": "search",
            "gsrsearch": query, "gsrlimit": "4", "prop": "extracts|pageimages", "exintro": "1",
            "explaintext": "1", "exchars": "900", "exlimit": "4", "pithumbsize": "800", "pilicense": "free",
        ]
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard !query.isEmpty, query.count <= 120, let url = components.url else {
            throw PublicDirectoryReadError.unsafeURL
        }
        let response = try await transport.readPublicContent(from: url, maximumBytes: 64000)
        guard
            response.statusCode == 200, response.finalURL == url, response.body.count <= 64000,
            response.contentType?.lowercased().hasPrefix("application/json") == true
        else {
            throw PublicDirectoryReadError.invalidResponse
        }
        let result = try JSONDecoder().decode(Response.self, from: response.body)
        guard result.error == nil else { throw PublicDirectoryReadError.invalidResponse }
        return Array((result.query?.pages ?? []).prefix(4))
    }
}

public extension CoachResearch {
    struct Study: Decodable, Sendable {
        fileprivate let pmid: String?
        public let title: String?
        public let pubYear: String?
        public let abstractText: String?
        public var source: String? {
            guard let pmid, let id = Int(pmid), id > 0 else { return nil }
            return "https://pubmed.ncbi.nlm.nih.gov/\(id)/"
        }
    }

    private struct Literature: Decodable {
        struct Results: Decodable { let result: [Study] }
        let resultList: Results
    }

    static func studies(
        _ query: String,
        transport: any PublicDirectoryHTTPTransport = URLSessionPublicDirectoryTransport()
    ) async throws -> [Study] {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.ebi.ac.uk"
        components.path = "/europepmc/webservices/rest/search"
        components.queryItems = [
            URLQueryItem(name: "query", value: "(\(query)) AND SRC:MED"),
            URLQueryItem(name: "resultType", value: "core"),
            URLQueryItem(name: "pageSize", value: "3"),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard !query.isEmpty, query.count <= 120, let url = components.url else {
            throw PublicDirectoryReadError.unsafeURL
        }
        let response = try await transport.readPublicContent(from: url, maximumBytes: 256_000)
        guard
            response.statusCode == 200, response.finalURL == url, response.body.count <= 256_000,
            response.contentType?.lowercased().hasPrefix("application/json") == true
        else {
            throw PublicDirectoryReadError.invalidResponse
        }
        let records = try JSONDecoder().decode(Literature.self, from: response.body)
        return records.resultList.result.prefix(3).filter { $0.source != nil }
    }
}
