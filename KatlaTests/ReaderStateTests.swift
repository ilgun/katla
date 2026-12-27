import Testing
@testable import Katla

@MainActor
struct ReaderStateTests {
    private let topics = (1...3).map {
        TopicSummary(title: "konu \($0)", count: "", path: SitePath(href: "/konu--\($0)")!)
    }

    private func reader() -> ReaderState {
        let reader = ReaderState()
        reader.setTopics(topics, in: .feed(.popular))
        return reader
    }

    @Test func goingBackKeepsTheTopicMarked() {
        let reader = reader()
        reader.selection = topics[1].path
        reader.selection = nil
        #expect(reader.currentTopic == topics[1].path)
        #expect(reader.currentTitle == "konu 2")
    }

    @Test func openingATopicAgainStartsItFresh() {
        let reader = reader()
        reader.selection = topics[0].path
        let first = reader.state(of: .fromList(topics[0].path))
        first.turn(to: 4)
        reader.push(topics[2].path)
        reader.selection = nil
        reader.selection = topics[0].path
        #expect(reader.state(of: .fromList(topics[0].path)) !== first)
        #expect(reader.detailPath.isEmpty)
    }

    @Test func wideningReopensTheTopicWithoutStartingItAgain() {
        let reader = reader()
        reader.selection = topics[0].path
        let screen = reader.state(of: .fromList(topics[0].path))
        screen.turn(to: 3)
        reader.push(topics[2].path)
        let visit = reader.visit
        reader.selection = nil
        reader.widen()
        #expect(reader.selection == topics[0].path)
        #expect(reader.visit == visit)
        #expect(reader.state(of: .fromList(topics[0].path)) === screen)
        #expect(screen.request.path.value == "/konu--1?p=3")
        #expect(reader.detailPath.map(\.path) == [topics[2].path])
    }

    @Test func closingAfterOnlyLookingGoesBackToTheList() {
        let reader = reader()
        reader.selection = topics[0].path
        reader.selection = nil
        reader.widen()
        reader.narrow()
        #expect(reader.selection == nil)
        #expect(reader.currentTopic == topics[0].path)
    }

    @Test func closingAfterReadingKeepsTheTopicOpen() {
        let reader = reader()
        reader.selection = topics[0].path
        reader.selection = nil
        reader.widen()
        reader.keepOpen()
        reader.narrow()
        #expect(reader.selection == topics[0].path)
    }

    @Test func closingWithTheTopicAlreadyOpenKeepsIt() {
        let reader = reader()
        reader.selection = topics[0].path
        reader.widen()
        reader.narrow()
        #expect(reader.selection == topics[0].path)
    }

    @Test func twoCopiesOfOneAddressTurnTheirPagesApart() throws {
        let reader = reader()
        reader.selection = topics[0].path
        let below = reader.state(of: .fromList(topics[0].path))
        reader.push(topics[0].path)
        let first = reader.state(of: try #require(reader.detailPath.last))
        first.turn(to: 5)
        reader.detailPath = []
        #expect(below.request.path == topics[0].path)

        reader.push(topics[0].path)
        let again = reader.state(of: try #require(reader.detailPath.last))
        #expect(again !== first)
        #expect(again.request.path == topics[0].path)
    }

    @Test func aPushedPageKeepsItsStateAcrossFolding() throws {
        let reader = reader()
        reader.selection = topics[0].path
        reader.push(topics[1].path)
        let pushed = try #require(reader.detailPath.last)
        let state = reader.state(of: pushed)
        state.turn(to: 3)
        reader.narrow()
        reader.widen()
        #expect(reader.detailPath == [pushed])
        #expect(reader.state(of: pushed) === state)
    }

    @Test func aPageStillOnThePathKeepsItsStateAtTheNextLink() throws {
        let reader = reader()
        reader.selection = topics[0].path
        reader.push(topics[1].path)
        let underneath = try #require(reader.detailPath.last)
        let state = reader.state(of: underneath)
        reader.push(topics[2].path)
        #expect(reader.state(of: underneath) === state)
    }

    @Test func aPageBackedOutOfIsForgottenAtTheNextLink() throws {
        let reader = reader()
        reader.selection = topics[0].path
        reader.push(topics[1].path)
        let popped = try #require(reader.detailPath.last)
        let state = reader.state(of: popped)
        reader.detailPath = []
        reader.push(topics[2].path)
        #expect(reader.state(of: popped) !== state)
    }

    @Test func aLinkToThePageOnScreenStaysThere() {
        let reader = reader()
        reader.selection = topics[0].path
        reader.follow(topics[0].path, from: topics[0].path)
        #expect(reader.detailPath.isEmpty)
        reader.follow(topics[1].path, from: topics[0].path)
        #expect(reader.detailPath.map(\.path) == [topics[1].path])
    }

    @Test func wideningWithNothingReadSelectsNothing() {
        let reader = reader()
        reader.widen()
        #expect(reader.selection == nil)
    }

    @Test func nextAndPreviousWalkTheListTheReaderCameFrom() {
        let reader = reader()
        reader.selection = topics[0].path
        #expect(reader.neighbor(-1) == nil)
        reader.list = .feed(.debe)
        reader.setTopics([], in: .feed(.debe))
        reader.step(1)
        #expect(reader.currentTopic == topics[1].path)
        reader.step(1)
        #expect(reader.currentTopic == topics[2].path)
        #expect(reader.neighbor(1) == nil)
        reader.step(1)
        #expect(reader.currentTopic == topics[2].path)
        #expect(reader.list == .feed(.debe))
    }

    @Test func aPageThatCannotBeReadIsAFailure() async {
        let state = TopicState(path: SitePath(href: "/konu--1")!)
        await state.load(from: Library(source: BrokenSource()))
        #expect(state.page == nil)
        #expect(state.failure?.hasPrefix(PageError.offline.localizedDescription) == true)
    }

    @Test func aLoadedPageIsNotLoadedAgain() async {
        let state = TopicState(path: SitePath(href: "/ornek-baslik--1")!)
        await state.load(from: Library(source: SampleSource()))
        #expect(state.page?.number == 2)
        await state.load(from: Library(source: BrokenSource()))
        #expect(state.page?.number == 2)
        #expect(state.failure == nil)
    }

    private final class BrokenSource: PageSource {
        func page(at path: SitePath) async throws -> SourcePage { throw PageError.offline }
    }
}
