import Foundation

/// One of the site's groups of topics, such as "#spor".
struct Channel: Identifiable, Hashable {
    /// As the site writes it, with the "#".
    let name: String
    /// Empty where the site gives none.
    let description: String
    /// The address the site gave. It is not the name ("#yeme-içme" is at ".../yeme%20icme"), and it
    /// is what makes two channels the same.
    let path: SitePath

    var id: SitePath { path }

    /// Where the site lists its channels.
    static let listPath = SitePath(href: "/kanallar")!

    /// The order of the channel screen: the pinned ones in the reader's order, then the others in
    /// Turkish alphabetical order, every channel once. A pin the site no longer lists stays; where
    /// it does list one, its name and description are the ones shown.
    static func ordered(pinned: [Channel], listed: [Channel]) -> (pinned: [Channel], others: [Channel]) {
        let byPath = Dictionary(listed.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<SitePath>()
        let first = pinned.filter { seen.insert($0.path).inserted }.map { byPath[$0.path] ?? $0 }
        let rest = listed.filter { seen.insert($0.path).inserted }.sorted(by: precedes)
        return (first, rest)
    }

    private static func precedes(_ one: Channel, _ other: Channel) -> Bool {
        let first = String(one.name.trimmingPrefix("#")), second = String(other.name.trimmingPrefix("#"))
        let order = first.compare(second, options: .caseInsensitive, range: nil, locale: Locale(identifier: "tr_TR"))
        return order == .orderedSame ? one.path.value < other.path.value : order == .orderedAscending
    }
}

/// A channel's topics: one page of them, or several added together.
struct ChannelPage {
    private(set) var topics: [TopicSummary]
    /// Where the next page is, if the site links to one.
    private(set) var next: SitePath?
    /// The pages added after the first, so that none is asked for twice.
    private var added: Set<SitePath> = []

    init(topics: [TopicSummary], next: SitePath?) {
        self.topics = topics
        self.next = next
    }

    /// Adds the page that was at `next`. Whether it holds only its own topics or all so far is not
    /// known, so a topic that is already there stays where it is and does not come again.
    mutating func add(_ page: ChannelPage) {
        var seen = Set(topics.map(Self.key))
        topics += page.topics.filter { seen.insert(Self.key($0)).inserted }
        if let next { added.insert(next) }
        next = page.next.flatMap { added.contains($0) ? nil : $0 }
    }

    /// A topic is the same one whatever filter its link carries, such as "?day=".
    private static func key(_ topic: TopicSummary) -> SitePath {
        topic.path.isTopic ? topic.path.unfiltered : topic.path
    }
}
