import Foundation

/// A page on the site, stored as an absolute path plus query ("/some-topic--123?p=2").
struct SitePath: Hashable {
    static let origin = URL(string: "https://eksisozluk.com/")!

    let value: String

    /// Accepts relative and absolute links. Returns nil for anything outside the site.
    init?(href: String) {
        guard let url = URL(string: href, relativeTo: Self.origin)?.absoluteURL,
              url.scheme == "https" || url.scheme == "http",
              url.host() == "eksisozluk.com" || url.host() == "www.eksisozluk.com",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        let path = parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath
        value = path + (parts.percentEncodedQuery.map { "?" + $0 } ?? "")
    }

    var url: URL { URL(string: value, relativeTo: Self.origin)!.absoluteURL }

    func page(_ number: Int) -> SitePath {
        settingQuery { items in
            items.removeAll { $0.name == "p" }
            items.append(URLQueryItem(name: "p", value: String(number)))
        }
    }

    /// The same topic without filters such as "?a=popular".
    var unfiltered: SitePath { settingQuery { $0.removeAll() } }

    var isFiltered: Bool {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.contains { $0.name == "a" || $0.name == "day" } ?? false
    }

    private func settingQuery(_ change: (inout [URLQueryItem]) -> Void) -> SitePath {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        var items = parts.queryItems ?? []
        change(&items)
        parts.queryItems = items.isEmpty ? nil : items
        return SitePath(href: parts.string!)!
    }
}
