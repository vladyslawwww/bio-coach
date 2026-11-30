public import Foundation

public enum PublicVenueSearchError: Error, Equatable, Sendable {
    case invalidQuery
}

/// Builds a no-key public web search URL from the only two facts allowed by this route.
public enum PublicVenueSearchURLBuilder {
    public static func searchURL(venueName: String, membershipName: String) throws -> URL {
        let venue = venueName.trimmingCharacters(in: .whitespacesAndNewlines)
        let membership = membershipName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !venue.isEmpty, !membership.isEmpty else {
            throw PublicVenueSearchError.invalidQuery
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.google.com"
        components.path = "/search"
        components.queryItems = [URLQueryItem(name: "q", value: "\(venue) \(membership)")]
        guard let url = components.url else { throw PublicVenueSearchError.invalidQuery }
        return url
    }
}
