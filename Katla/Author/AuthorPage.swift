import Foundation
import Kanna
import Observation

/// An entry on an author's page, with the topic it is under.
struct AuthorEntry: Identifiable {
    let entry: Entry
    let topic: String
    /// Where the title leads, when the page says.
    let path: SitePath?

    var id: Entry.ID { entry.id }
}

/// An author's recent entries. The address and the markup they are read from come from ek$ilik
/// (Emre Isik, MIT, see THIRD_PARTY_NOTICES.md).
enum AuthorPage {
    static func address(of name: String) -> SitePath {
        var parts = URLComponents()
        parts.path = "/son-entryleri"
        parts.queryItems = [URLQueryItem(name: "nick", value: name), URLQueryItem(name: "p", value: "1")]
        return SitePath(href: parts.string!.replacing("+", with: "%2B"))!
    }

    /// Anything that does not hold entries with their titles is a failure, never an author with
    /// nothing written.
    static func entries(in html: String) throws -> [AuthorEntry] {
        guard let document = try? HTML(html: html, encoding: .utf8) else { throw PageError.unexpectedPage }
        let items = document.xpath("//ul[starts-with(@id, 'entry-item-list')]/li[@data-id]")
        let entries = try items.map { item -> AuthorEntry in
            guard let entry = PageParser.entry(in: item),
                  let heading = item.at_xpath("preceding::h1[starts-with(@id, 'title')][1]"),
                  let title = (heading["data-title"] ?? heading.text)?.collapsingWhitespace, !title.isEmpty
            else { throw PageError.unexpectedPage }
            var path: SitePath?
            if let slug = heading["data-slug"], let id = heading["data-id"] {
                path = SitePath(href: "/\(slug)--\(id)")
            }
            return AuthorEntry(entry: entry, topic: title, path: path)
        }
        guard !entries.isEmpty else { throw PageError.unexpectedPage }
        return entries
    }
}

/// One author page on screen.
@Observable
final class AuthorState {
    let name: String
    private(set) var entries: [AuthorEntry]?
    private(set) var failure: String?
    private(set) var attempt = 0

    init(name: String) {
        self.name = name
    }

    func retry() {
        attempt += 1
    }

    func load(from library: Library) async {
        guard entries == nil else { return }
        failure = nil
        do {
            let loaded = try await library.entries(by: name)
            if !Task.isCancelled { entries = loaded }
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}
