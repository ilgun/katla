import Foundation

/// What the site's autocomplete finds. The address and the shape of the answer come from
/// ek$ilik (Emre Isik, MIT, see THIRD_PARTY_NOTICES.md).
struct SearchResults: Equatable {
    var titles: [String]
    var authors: [String]

    var isEmpty: Bool { titles.isEmpty && authors.isEmpty }

    /// Anything but the expected answer is a failure, never "no results".
    static func parse(_ body: String) throws -> SearchResults {
        guard let json = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any],
              let titles = json["Titles"] as? [String], let authors = json["Nicks"] as? [String]
        else { throw PageError.unexpectedPage }
        return SearchResults(titles: titles, authors: authors)
    }

    /// The words as they are asked for: spaces tidied, and lower case the Turkish way, as the
    /// site writes its titles ("IŞIK" is "ışık" and "İZ" is "iz").
    static func term(_ typed: String) -> String {
        typed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .lowercased(with: Locale(identifier: "tr_TR"))
    }

    /// Fewer letters than this are not worth asking the site about.
    static let shortest = 2

    static func address(of term: String) -> SitePath {
        var parts = URLComponents()
        parts.path = "/autocomplete/query"
        parts.queryItems = [URLQueryItem(name: "q", value: term)]
        return SitePath(href: parts.string!.replacing("+", with: "%2B"))!
    }

    /// A title leads to its topic through the site's own search address, as a "(bkz: ...)" does.
    static func topic(titled title: String) -> SitePath? {
        var parts = URLComponents()
        parts.path = "/"
        parts.queryItems = [URLQueryItem(name: "q", value: title)]
        return parts.string.flatMap { SitePath(href: $0.replacing("+", with: "%2B")) }
    }
}
