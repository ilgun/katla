import Foundation

/// A page on the site ("/some-topic--123?p=2"). Its host is always the site's own.
struct SitePath: Hashable {
    static let origin = URL(string: "https://eksisozluk.com/")!

    private let path: String
    private let query: String?

    /// Accepts relative and absolute links. Returns nil for anything outside the site.
    init?(href: String) {
        guard let url = URL(string: href, relativeTo: Self.origin)?.absoluteURL,
              url.scheme == "https" || url.scheme == "http",
              url.host() == "eksisozluk.com" || url.host() == "www.eksisozluk.com",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        self.init(parts)
    }

    private init(_ parts: URLComponents) {
        path = parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath
        query = parts.percentEncodedQuery
    }

    var value: String { path + (query.map { "?" + $0 } ?? "") }

    var url: URL { components.url! }

    /// Topics, single entries and "(bkz: ...)" searches: the pages the app can show itself.
    var isReadable: Bool {
        if path == "/" { return queryNames.contains("q") }
        return path.wholeMatch(of: /\/entry\/\d+/) != nil || path.wholeMatch(of: /\/[^\/]+--\d+/) != nil
    }

    /// The app's own address for an author's page, which holds the name as the site writes it.
    static func author(_ name: String) -> SitePath {
        var parts = URLComponents()
        parts.path = "/biri/" + name
        return SitePath(href: parts.string!)!
    }

    /// The app's own address for a saved copy of a topic.
    static func saved(_ address: String) -> SitePath {
        var parts = URLComponents()
        parts.path = "/kayitli"
        parts.queryItems = [URLQueryItem(name: "k", value: address)]
        return SitePath(href: parts.string!.replacing("+", with: "%2B"))!
    }

    var savedAddress: String? {
        path == "/kayitli" ? components.queryItems?.first { $0.name == "k" }?.value : nil
    }

    /// Where this is on the site, for sharing and Safari.
    var web: SitePath { savedAddress.flatMap(SitePath.init(href:)) ?? self }

    var authorName: String? {
        guard path.hasPrefix("/biri/") else { return nil }
        return String(path.dropFirst("/biri/".count)).removingPercentEncoding
    }

    var pageNumber: Int? {
        components.queryItems?.first { $0.name == "p" }?.value.flatMap(Int.init)
    }

    var isTopic: Bool { path.wholeMatch(of: /\/[^\/]+--\d+/) != nil }

    /// A channel's list of topics, in either of the site's two forms.
    var isChannel: Bool { path.wholeMatch(of: /\/basliklar\/(m\/)?kanal\/[^\/]+/) != nil }

    /// What the two forms of a channel's address have in common: the one without "m/". For
    /// telling channels apart; the address that is opened stays the one the site gave.
    var channelKey: SitePath {
        var parts = components
        parts.percentEncodedPath = path.replacing(/^\/basliklar\/m\/kanal\//, with: "/basliklar/kanal/")
        return SitePath(parts)
    }

    /// A topic opened from olay: only its new entries.
    var isTracked: Bool {
        components.queryItems?.contains { $0.name == "a" && $0.value == "tracked" } == true
    }

    var isFiltered: Bool { queryNames.contains("a") || queryNames.contains("day") }

    func page(_ number: Int) -> SitePath {
        settingQuery { items in
            items.removeAll { $0.name == "p" }
            items.append(URLQueryItem(name: "p", value: String(number)))
        }
    }

    /// The same topic without filters such as "?a=popular".
    var unfiltered: SitePath { settingQuery { $0.removeAll() } }

    // Built from parts rather than by resolving `value`: a path like "//example.com" would
    // otherwise be read as another host.
    private var components: URLComponents {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "eksisozluk.com"
        parts.percentEncodedPath = path
        parts.percentEncodedQuery = query
        return parts
    }

    private var queryNames: [String] { components.queryItems?.map(\.name) ?? [] }

    // Works on the encoded items so that "%2B" doesn't turn into a space.
    private func settingQuery(_ change: (inout [URLQueryItem]) -> Void) -> SitePath {
        var parts = components
        var items = parts.percentEncodedQueryItems ?? []
        change(&items)
        parts.percentEncodedQueryItems = items.isEmpty ? nil : items
        return SitePath(parts)
    }
}
