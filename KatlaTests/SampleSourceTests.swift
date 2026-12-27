import Testing
@testable import Katla

@MainActor
struct SampleSourceTests {
    @Test(arguments: Feed.allCases)
    func everySampleTopicOpens(_ feed: Feed) async throws {
        let library = Library(source: SampleSource())
        let topics = try await library.topics(in: feed)
        #expect(topics.count == (feed == .debe ? 12 : feed == .olay ? 3 : 24))
        for topic in topics {
            let page = try await library.topicPage(at: topic.path)
            #expect(page.title == topic.title)
            #expect(!page.entries.isEmpty)
        }
    }
}
