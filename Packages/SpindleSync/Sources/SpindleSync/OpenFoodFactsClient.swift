public import Foundation
public import SpindleDomain

/// What a barcode lookup found.
public enum FoodLookup: Equatable, Sendable {
    case found(Food)
    /// Listed without the energy, protein, carbohydrates or fat needed to log it.
    case incomplete(name: String?)
    case notFound
}

public enum FoodLookupError: Error, Equatable, Sendable {
    case invalidBarcode
    case busy
    case unavailable
}

/// Looks up one scanned product at a time. Sends only the barcode.
public struct OpenFoodFactsClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let fields = [
        "product_name_pl", "product_name", "brands", "product_quantity",
        "product_quantity_unit", "serving_quantity", "serving_quantity_unit", "nutriments",
    ]
    private static let maxBytes = 1_048_576

    private let transport: Transport

    public init(transport: @escaping Transport) {
        self.transport = transport
    }

    public static var live: Self {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        return Self { request in
            let (bytes, response) = try await session.bytes(for: request)
            defer { bytes.task.cancel() }
            // One byte too many is enough to refuse a reply, so the rest never loads.
            let data = try await bytes.prefix(maxBytes + 1).reduce(into: Data()) { $0.append($1) }
            return (data, response)
        }
    }

    public func product(barcode: String) async throws -> FoodLookup {
        guard (8 ... 14).contains(barcode.count), barcode.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            throw FoodLookupError.invalidBarcode
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "world.openfoodfacts.org"
        components.path = "/api/v2/product/\(barcode).json"
        components.queryItems = [URLQueryItem(name: "fields", value: Self.fields.joined(separator: ","))]
        guard let url = components.url else { throw FoodLookupError.invalidBarcode }
        var request = URLRequest(url: url)
        request.setValue("Spindle/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        // Otherwise the system adds the languages set on the phone.
        request.setValue("en", forHTTPHeaderField: "Accept-Language")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch is URLError {
            throw FoodLookupError.unavailable
        }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 404: return .notFound
        case 429, 503: throw FoodLookupError.busy
        default: throw FoodLookupError.unavailable
        }
        guard data.count <= Self.maxBytes else { throw FoodLookupError.unavailable }
        do {
            let reply = try JSONDecoder().decode(OpenFoodFactsReply.self, from: data)
            guard let product = reply.product else { return .notFound }
            return product.lookup(barcode: barcode)
        } catch {
            throw FoodLookupError.unavailable
        }
    }
}
