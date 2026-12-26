import Foundation
import Observation

/// Where the app gets its pages: the live site, or invented sample pages in debug builds.
@Observable
final class Library {
    let session: WebSession?
    let opensFirstTopic: Bool
    @ObservationIgnored private let source: any PageSource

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

    func search(_ term: String) async throws -> SearchResults {
        try SearchResults.parse(await source.page(at: SearchResults.address(of: term)).html)
    }

    func entries(by name: String) async throws -> [AuthorEntry] {
        try AuthorPage.entries(in: await source.page(at: AuthorPage.address(of: name)).html)
    }

    func topicPage(at path: SitePath) async throws -> TopicPage {
        try PageParser.topicPage(in: await source.page(at: path))
    }
}
