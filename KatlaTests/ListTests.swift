import Foundation
import Testing
@testable import Katla

@MainActor
struct ListTests {
    /// A channel whose first and second page are invented here. It can hold an answer back, or fail.
    private final class PagedSource: PageSource {
        var asked: [String] = []
        var isFailing = false
        var isHolding = false
        var held: [CheckedContinuation<Void, Never>] = []

        func release() {
            held.forEach { $0.resume() }
            held = []
        }

        func page(at path: SitePath) async throws -> SourcePage {
            asked.append(path.value)
            if isHolding { await withCheckedContinuation { held.append($0) } }
            if isFailing { throw PageError.offline }
            let items = (8...10).map { #"<li><a href="/konu--\#($0)?day=x">konu \#($0)</a></li>"# }.joined()
            return SourcePage(path: path, html: #"<nav id="partial-index"><ul class="topic-list">\#(items)</ul></nav>"#)
        }
    }

    private let spor = SampleSource.channels[0]
    private let bilim = SampleSource.channels[2]
    private var channel: Listing { .channel(spor) }
    private let second = SitePath(href: "/basliklar/kanal/spor?p=2")!

    private func topics(_ numbers: ClosedRange<Int>, _ filter: String = "?day=x") -> [TopicSummary] {
        numbers.map { TopicSummary(title: "konu \($0)", count: "", path: SitePath(href: "/konu--\($0)\(filter)")!) }
    }

    /// A reader in #spor with seven topics and a next page.
    private func reader() -> ReaderState {
        let reader = ReaderState()
        reader.list = channel
        reader.setList(ChannelPage(topics: topics(1...7), next: second), in: channel)
        return reader
    }

    @Test func theAppOpensOnGundemAndShowsTheListsInOrder() {
        #expect(ReaderState().list == .feed(.popular))
        #expect(Feed.allCases.map(\.title) == ["bugün", "gündem", "debe", "olay"])
    }

    @Test func aChannelIsTheSameByItsAddressAndNotItsName() {
        let renamed = Channel(name: "#sporlar", description: "", path: SitePath(href: "/basliklar/m/kanal/spor")!)
        #expect(Listing.channel(renamed) == channel)
        let namesake = Channel(name: spor.name, description: spor.description, path: bilim.path)
        #expect(Listing.channel(namesake) != channel)
        #expect(Listing.channel(spor) != .feed(.popular))
    }

    @Test func aTopicIsMarkedInEveryListItIsIn() {
        let reader = ReaderState()
        reader.selection = SitePath(href: "/konu--1?a=popular")
        #expect(reader.isCurrent(SitePath(href: "/konu--1?a=popular")!))
        #expect(reader.isCurrent(SitePath(href: "/konu--1?day=2026-12-25")!))
        #expect(!reader.isCurrent(SitePath(href: "/konu--2?a=popular")!))
        reader.selection = SitePath(href: "/entry/900")
        #expect(!reader.isCurrent(SitePath(href: "/entry/901")!))
    }

    @Test func theMarkedRowOfAnotherListOpensThatListsVersion() {
        let reader = reader()
        reader.setTopics(topics(1...3, "?a=popular"), in: .feed(.popular))
        reader.selection = topics(1...7)[0].path
        let visit = reader.visit
        reader.list = .feed(.popular)
        // Only the list changed: the topic is as it was, and next topic still walks the channel.
        #expect(reader.visit == visit)
        #expect(reader.neighbor(1) == topics(2...2)[0].path)
        reader.selection = topics(1...1, "?a=popular")[0].path
        #expect(reader.visit == visit + 1)
        #expect(reader.neighbor(1) == topics(2...2, "?a=popular")[0].path)
    }

    @Test func theSameRowInAnotherListIsWalkedFromThere() {
        let reader = reader()
        let other = Listing.channel(bilim)
        reader.setTopics(topics(1...1) + topics(20...21), in: other)
        reader.selection = topics(1...7)[0].path
        reader.list = other
        reader.selection = topics(1...7)[0].path
        #expect(reader.neighbor(1) == topics(20...20)[0].path)
    }

    @Test func nextTopicGoesOnIntoAPageLoadedForIt() async {
        let source = PagedSource()
        let library = Library(source: source)
        let reader = reader()
        reader.selection = topics(1...7)[1].path
        await reader.loadMoreAhead(from: library)
        #expect(source.asked.isEmpty, "Not yet among the last five")
        reader.step(1)
        // Another list on screen: the one walked still gets its page.
        reader.list = .feed(.popular)
        await reader.loadMoreAhead(from: library)
        #expect(source.asked == [second.value])
        #expect(reader.lists[channel]?.topics.count == 10)
        for _ in 0..<7 { reader.step(1) }
        #expect(reader.currentTopic == topics(10...10)[0].path)
        #expect(reader.neighbor(1) == nil)
    }

    @Test func oneRequestAtATime() async {
        let source = PagedSource()
        source.isHolding = true
        let library = Library(source: source)
        let reader = reader()
        let first = Task { await reader.loadMore(channel, from: library) }
        while source.held.isEmpty { await Task.yield() }
        #expect(reader.loadingMore == [channel])
        let second = Task { await reader.loadMore(channel, from: library) }
        for _ in 0..<20 { await Task.yield() }
        #expect(source.asked.count == 1)
        source.release()
        await first.value
        await second.value
        #expect(reader.loadingMore.isEmpty)
        #expect(reader.lists[channel]?.topics.count == 10)
    }

    @Test func aFailedPageWaitsForTheReader() async {
        let source = PagedSource()
        source.isFailing = true
        let library = Library(source: source)
        let reader = reader()
        await reader.loadMore(channel, from: library)
        #expect(reader.moreFailures[channel] == PageError.offline.localizedDescription)
        #expect(reader.loadingMore.isEmpty)
        await reader.loadMore(channel, from: library)
        #expect(source.asked.count == 1, "Asked again by itself")
        #expect(reader.lists[channel]?.topics.count == 7)
        source.isFailing = false
        await reader.retryMore(channel, from: library)
        #expect(source.asked.count == 2)
        #expect(reader.moreFailures[channel] == nil)
        #expect(reader.lists[channel]?.topics.count == 10)
    }

    @Test func aRefreshStartsAgainWithTheFirstPage() async {
        let source = PagedSource()
        source.isHolding = true
        let library = Library(source: source)
        let reader = reader()
        let late = Task { await reader.loadMore(channel, from: library) }
        while source.held.isEmpty { await Task.yield() }
        reader.setList(ChannelPage(topics: topics(1...2), next: second), in: channel)
        #expect(reader.loadingMore.isEmpty)
        source.release()
        await late.value
        #expect(reader.lists[channel]?.topics.count == 2, "An answer from before the refresh was added")
        source.isHolding = false
        await reader.loadMore(channel, from: library)
        #expect(reader.lists[channel]?.topics.count == 5)
    }

    @Test func leavingTheChannelScreenForgetsAFailedLoad() async {
        let source = PagedSource()
        source.isFailing = true
        let list = ChannelList()
        await list.load(from: Library(source: source), pins: PinList(defaults: UserDefaults(suiteName: "leaving")!))
        #expect(list.failure != nil)
        list.leave()
        #expect(list.failure == nil)
    }

    @Test func aPlaceStillWaitingIsNotCarriedToAnotherList() {
        let reader = reader()
        reader.listTops[channel] = topics(3...3)[0].path
        reader.keepListPlace()
        #expect(reader.listPlace == topics(3...3)[0].path)
        reader.list = .feed(.popular)
        #expect(reader.listPlace == nil)
    }

    @Test func aChannelFromTheChannelScreenStartsAtTheTop() {
        let reader = reader()
        reader.widen()
        reader.listTops[channel] = topics(3...3)[0].path
        reader.show(.channels)
        reader.showChannel(spor)
        #expect(reader.panels.isEmpty)
        #expect(reader.listTops[channel] == nil)
        #expect(reader.listPlace == topics(1...1)[0].path)
        reader.showChannel(bilim)
        #expect(reader.list == .channel(bilim))
    }

    @Test func closedAChannelIsNotLeftUnderTheTopic() {
        let reader = reader()
        reader.widen()
        reader.selection = topics(1...7)[0].path
        reader.show(.channels)
        // Read on, then folded: the topic is kept, with the channels over it.
        reader.keepOpen()
        reader.narrow()
        #expect(reader.selection != nil)
        reader.showChannel(bilim)
        #expect(reader.selection == nil)
        #expect(reader.currentTopic == topics(1...7)[0].path)
    }
}
