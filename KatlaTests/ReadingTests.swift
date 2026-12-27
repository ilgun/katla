import Testing
@testable import Katla

/// Milestone 3: the list that recedes, the next topic, the filtered count and the failed topic.
@MainActor
struct ReadingTests {
    private let topics = [
        TopicSummary(title: "bir", count: "128", path: SitePath(href: "/bir--1?a=popular")!),
        TopicSummary(title: "iki", count: "2,1b", path: SitePath(href: "/iki--2?a=popular")!),
        TopicSummary(title: "üç", count: "", path: SitePath(href: "/entry/3")!)
    ]

    private func reader() -> ReaderState {
        let reader = ReaderState()
        reader.setTopics(topics, in: .feed(.popular))
        return reader
    }

    @Test func theListRecedesAfterTwentyFourPoints() {
        let reader = reader()
        reader.read(23)
        #expect(!reader.isListFaded)
        reader.read(1)
        #expect(reader.isListFaded)
        reader.restoreList()
        reader.read(23)
        #expect(!reader.isListFaded, "Counted again from nothing")
    }

    @Test func choosingATopicOrATabRestoresTheList() {
        let reader = reader()
        reader.read(100)
        reader.selection = topics[0].path
        #expect(!reader.isListFaded)
        reader.read(100)
        reader.step(1)
        #expect(!reader.isListFaded)
        reader.read(100)
        reader.list = .feed(.today)
        #expect(!reader.isListFaded)
    }

    @Test func nextTopicAsksTheListToShowItAndStopsAtTheLast() {
        let reader = reader()
        reader.selection = topics[1].path
        #expect(reader.reveal == nil, "A topic tapped in the list is already in sight")
        reader.step(1)
        #expect(reader.currentTopic == topics[2].path)
        #expect(reader.reveal == topics[2].path)
        reader.revealed()
        #expect(reader.neighbor(1) == nil)
        reader.step(1)
        #expect(reader.currentTopic == topics[2].path)
        #expect(reader.reveal == nil)
    }

    @Test func theCountIsTheListsOwnAndOnlyForItsFilteredTopic() {
        let reader = reader()
        reader.selection = topics[0].path
        #expect(reader.todayCount(for: .fromList(topics[0].path)) == "128")
        #expect(reader.todayCount(for: .fromList(topics[0].path.unfiltered)) == nil)
        reader.push(topics[1].path)
        #expect(reader.todayCount(for: reader.detailPath[0]) == nil, "Reached by a link")
        reader.selection = topics[2].path
        #expect(reader.todayCount(for: .fromList(topics[2].path)) == nil, "debe counts nothing")
    }

    @Test func theListDoesNotRecedeUnderAFinger() {
        let reader = reader()
        reader.isListBusy = true
        reader.read(100)
        #expect(!reader.isListFaded)
        reader.isListBusy = false
        reader.read(100)
        #expect(reader.isListFaded)
    }

    @Test func aListMadeAnewGoesWhereItWas() {
        let reader = reader()
        reader.listTops[.feed(.popular)] = topics[1].path
        reader.keepListPlace()
        #expect(reader.listPlace == topics[1].path)
        reader.list = .feed(.today)
        reader.list = .feed(.popular)
        reader.keepListPlace()
        #expect(reader.listPlace == nil, "Another tab and back leaves the list at its top")
        reader.selection = topics[0].path
        reader.step(1)
        reader.keepListPlace()
        #expect(reader.listPlace == topics[1].path)
    }

    @Test func aTopicThatCouldNotBeReachedSaysThePlaceIsKept() async {
        let state = TopicState(path: topics[0].path)
        await state.load(from: Library(source: SampleSource(state: "failed")))
        #expect(state.failure == "Bağlantını kontrol edip yeniden dene. Kaldığın yer duruyor.")
    }
}
