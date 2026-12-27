import Foundation
import Observation

/// The site has ended the reader's session.
struct SessionEnded: Error {}

/// Where the app gets its pages: the live site, or invented sample pages in debug builds.
@Observable
final class Library {
    let session: WebSession?
    let opensFirstTopic: Bool
    @ObservationIgnored private let source: any PageSource
    /// Where saved topics are read from.
    @ObservationIgnored var saved: SavedStore?

    init(source: any PageSource, opensFirstTopic: Bool = false) {
        self.source = source
        self.opensFirstTopic = opensFirstTopic
        session = source as? WebSession
    }

    static func forLaunch() -> Library {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-sample") {
            let state = arguments.firstIndex(of: "-state").flatMap { arguments.dropFirst($0 + 1).first }
            return Library(source: SampleSource(state: state), opensFirstTopic: arguments.contains("-open-first"))
        }
        if arguments.contains("-check") { return Library(source: WebSession.standingIn()) }
        #endif
        return Library(source: WebSession())
    }

    func topics(in feed: Feed) async throws -> [TopicSummary] {
        try PageParser.topics(in: await source.page(at: feed.path).html)
    }

    /// The first page of a list; the site's own three have only the one.
    func firstPage(of list: Listing) async throws -> ChannelPage {
        switch list {
        case .feed(.olay): ChannelPage(topics: try await olay(), next: nil)
        case .feed(let feed): ChannelPage(topics: try await topics(in: feed), next: nil)
        case .channel(let channel): try await channelPage(at: channel.path)
        }
    }

    /// Throws `SessionEnded` where the page says that nobody is signed in.
    private func olay() async throws -> [TopicSummary] {
        let html = try await source.page(at: OlayPage.path).html
        if SignedInMarks.read(html) == .signedOut { throw SessionEnded() }
        return try OlayPage.rows(in: html)
    }

    func channels() async throws -> [Channel] {
        try PageParser.channels(in: await source.page(at: Channel.listPath).html)
    }

    /// The first page is at the channel's own address, each later one at the `next` before it.
    /// An answer from anywhere but a channel is not shown under this one's name. Which channel is not
    /// asked: the site may rename or respell an address.
    func channelPage(at path: SitePath) async throws -> ChannelPage {
        let page = try await source.page(at: path)
        guard page.path.isChannel else { throw PageError.notFound }
        return try PageParser.channelPage(in: page.html)
    }

    func search(_ term: String) async throws -> SearchResults {
        try SearchResults.parse(await source.page(at: SearchResults.address(of: term)).html)
    }

    func entries(by name: String) async throws -> [AuthorEntry] {
        try AuthorPage.entries(in: await source.page(at: AuthorPage.address(of: name)).html)
    }

    func topicPage(at path: SitePath) async throws -> TopicPage {
        if let address = path.savedAddress { return try savedPage(at: path, of: address) }
        return try PageParser.topicPage(in: await source.page(at: path))
    }

    func quietTopicPage(at path: SitePath) async throws -> TopicPage {
        try PageParser.topicPage(in: await source.quietPage(at: path))
    }

    /// A page of a saved copy, without the network. Its pages are those that were kept.
    private func savedPage(at path: SitePath, of address: String) throws -> TopicPage {
        guard let topic = saved?.topic(at: address), topic.kept > 0 else { throw PageError.notFound }
        let number = min(max(path.pageNumber ?? 1, 1), topic.kept)
        guard let entries = saved?.page(number, of: address) else { throw PageError.unexpectedPage }
        let copy = topic.isComplete
            ? String(localized: "çevrimdışı kopya, \(topic.date)")
            : String(localized: "eksik çevrimdışı kopya, \(topic.date): \(topic.kept) / \(topic.total) sayfa")
        return TopicPage(
            path: path, title: topic.title, entries: entries, number: number, count: topic.kept, copy: copy)
    }
}
