import Foundation
import Testing
@testable import Katla

/// Channels: the site's list, a channel's topics page by page, and the order of the channel screen.
@MainActor
struct ChannelTests {
    private func path(_ href: String) throws -> SitePath {
        try #require(SitePath(href: href))
    }

    private func channel(_ name: String, _ address: String? = nil) throws -> Channel {
        let address = address ?? "/basliklar/kanal/\(name.dropFirst())"
        return Channel(name: name, description: "", path: try path(address))
    }

    private func item(_ name: String, _ href: String, _ rest: String = "<p>açıklama</p>") -> String {
        """
        <li><button type="button" class="channel-button" data-follow-url="" data-followed="false">takip et</button>
        <h3><a class="index-link" href="\(href)" title="x">\(name)</a></h3>\(rest)</li>
        """
    }

    private func list(_ items: String...) -> String {
        #"<ul id="channel-follow-list" data-login-url="/giris">"# + items.joined() + "</ul>"
    }

    @Test(arguments: ["/basliklar/kanal/", "/basliklar/m/kanal/"])
    func readsBothFormsOfTheList(_ prefix: String) throws {
        let channels = try PageParser.channels(in: list(
            item(" #yeme-içme ", prefix + "yeme%20icme", "<p>\n  ocak başı,\n  çay  </p>"),
            item("#ekşi-sözlük", prefix + "eksi%20sozluk")
        ))
        try #require(channels.count == 2)
        #expect(channels.map(\.name) == ["#yeme-içme", "#ekşi-sözlük"])
        #expect(channels[0].description == "ocak başı, çay")
        #expect(channels.map(\.path.value) == [prefix + "yeme%20icme", prefix + "eksi%20sozluk"])
    }

    @Test func leavesOutWhatCannotBeOpenedAndKeepsEachOnce() throws {
        let channels = try PageParser.channels(in: list(
            "<li>reklam</li>",
            "<li><h3>#adressiz</h3><p>x</p></li>",
            item("#boş", ""),
            item("#çapa", "#"),
            item("#dışarı", "https://example.com/basliklar/kanal/x"),
            item("#başka-sayfa", "/iletisim"),
            item("  ", "/basliklar/kanal/adsiz"),
            item("#spor", "/basliklar/kanal/spor", ""),
            item("#spor yine", "/basliklar/kanal/spor"),
            item("#bilim", "/basliklar/kanal/bilim")
        ))
        #expect(channels.map(\.name) == ["#spor", "#bilim"])
        #expect(channels.first?.description == "")
    }

    @Test(arguments: [
        "<p>merhaba</p>", "", #"<ul class="topic-list"><li><a href="/a--1">a</a></li></ul>"#,
        #"<ul id="channel-follow-list"></ul>"#, #"<ul id="channel-follow-list"><li>reklam</li></ul>"#
    ])
    func aPageWithoutChannelsIsNoList(_ html: String) {
        #expect(throws: PageError.unexpectedPage) { try PageParser.channels(in: html) }
    }

    private func topics(_ items: String, more: String? = nil) -> String {
        let link = more.map { #"<a class="index-link" id="quick-index-continue-link" href="\#($0)">devamı</a>"# } ?? ""
        return #"""
        <nav id="partial-index"><div id="left-index"><h2 title="#spor">#spor</h2></div>
        <ul class="topic-list partial" data-timestamp="1">\#(items)
        <li id="sponsored-index-item-first" style="">reklam</li></ul>
        <div class="quick-index-continue-link-container">\#(link)</div></nav>
        """#
    }

    private func topic(_ number: Int, _ day: String = "2026-10-12", count: String? = nil) -> String {
        let counter = count.map { " <small>\($0)</small>" } ?? ""
        return #"<li><a href="/konu--\#(number)?day=\#(day)">konu \#(number)\#(counter)</a></li>"#
    }

    @Test func readsAChannelsTopicsAndTheNextPage() throws {
        let page = try PageParser.channelPage(in: topics(
            topic(1, count: "12") + topic(2), more: "/basliklar/kanal/spor?p=2"))
        #expect(page.topics.map(\.title) == ["konu 1", "konu 2"])
        #expect(page.topics.map(\.count) == ["12", ""], "No number where the site gives none")
        #expect(page.next?.value == "/basliklar/kanal/spor?p=2")
    }

    @Test(arguments: [nil, "", "#", "https://example.com/basliklar/kanal/spor?p=2"])
    func noNextPageWithoutALinkToOne(_ href: String?) throws {
        #expect(try PageParser.channelPage(in: topics(topic(1), more: href)).next == nil)
    }

    @Test func anEmptyChannelHasTheListButAMissingListIsAnError() throws {
        #expect(try PageParser.channelPage(in: topics("")).topics.isEmpty)
        #expect(throws: PageError.unexpectedPage) {
            try PageParser.channelPage(in: #"<nav id="partial-index"><h2>#spor</h2></nav>"#)
        }
    }

    @Test(arguments: [true, false])
    func addingAPageRepeatsNoTopic(_ holdsAllSoFar: Bool) throws {
        var all = try PageParser.channelPage(in: topics(
            topic(1) + topic(2), more: "/basliklar/kanal/spor?p=2"))
        // Page 2 may hold only its own topics or all so far; a topic may also come with another day.
        let before = holdsAllSoFar ? topic(1) + topic(2) : topic(2, "2026-10-11")
        all.add(try PageParser.channelPage(in: topics(before + topic(3), more: "/basliklar/kanal/spor?p=3")))
        #expect(all.topics.map(\.title) == ["konu 1", "konu 2", "konu 3"])
        #expect(all.next?.value == "/basliklar/kanal/spor?p=3")
        all.add(try PageParser.channelPage(in: topics(topic(4))))
        #expect(all.topics.map(\.title) == ["konu 1", "konu 2", "konu 3", "konu 4"])
        #expect(all.next == nil)
    }

    @Test func noPageIsAskedForTwice() throws {
        let second = "/basliklar/kanal/spor?p=2", third = "/basliklar/kanal/spor?p=3"
        var all = try PageParser.channelPage(in: topics(topic(1), more: second))
        all.add(try PageParser.channelPage(in: topics(topic(2), more: second)))
        #expect(all.next == nil, "A page that links to itself")

        all = try PageParser.channelPage(in: topics(topic(1), more: second))
        all.add(try PageParser.channelPage(in: topics(topic(2), more: third)))
        all.add(try PageParser.channelPage(in: topics(topic(3), more: second)))
        #expect(all.next == nil, "Back to an earlier page")
    }

    @Test(arguments: [("/basliklar/kanal/", "/basliklar/m/kanal/"), ("/basliklar/m/kanal/", "/basliklar/kanal/")])
    func bothFormsOfAnAddressAreOneChannel(_ one: String, _ other: String) throws {
        let first = try channel("#spor", one + "spor"), second = try channel("#spor", other + "spor")
        #expect(first.id == second.id)
        #expect(first.path != second.path, "Each keeps the address it was given")
        let listed = try PageParser.channels(in: list(
            item("#spor", one + "spor"), item("#spor", other + "spor"), item("#bilim", other + "bilim")))
        #expect(listed.map(\.path.value) == [one + "spor", other + "bilim"])
        let order = Channel.ordered(pinned: [first, second], listed: [second])
        #expect(order.pinned == [second], "Once, at the address listed now")
        #expect(order.others.isEmpty)
        #expect(Channel.ordered(pinned: [], listed: [first, second]).others == [first])
    }

    /// Answers every request with a channel's markup, but from an address of its own.
    private final class Elsewhere: PageSource {
        let address: SitePath
        let html: String

        init(_ address: SitePath, _ html: String) {
            self.address = address
            self.html = html
        }

        func page(at path: SitePath) async throws -> SourcePage {
            SourcePage(path: address, html: html)
        }
    }

    @Test(arguments: ["/", "/basliklar/gundem", "/konu--12"])
    func anAnswerFromElsewhereIsNotTheChannel(_ address: String) async throws {
        let library = Library(source: Elsewhere(try path(address), topics(topic(1))))
        let spor = try path("/basliklar/kanal/spor")
        await #expect(throws: PageError.notFound) { try await library.channelPage(at: spor) }
    }

    @Test(arguments: ["/basliklar/m/kanal/spor", "/basliklar/kanal/sporlar?p=2"])
    func anAnswerFromAnotherChannelAddressIsRead(_ address: String) async throws {
        let library = Library(source: Elsewhere(try path(address), topics(topic(1))))
        #expect(try await library.channelPage(at: try path("/basliklar/kanal/spor")).topics.count == 1)
    }

    @Test func aPageThatBringsNothingNewIsTheLast() throws {
        func page(_ items: String, _ number: Int) throws -> ChannelPage {
            try PageParser.channelPage(in: topics(items, more: "/basliklar/kanal/spor?p=\(number)"))
        }
        var all = try page(topic(1) + topic(2), 2)
        all.add(try page(topic(1) + topic(2), 3))
        #expect(all.next == nil)
        #expect(all.topics.count == 2)
        all = try page(topic(1), 2)
        all.add(try page(topic(2), 3))
        #expect(all.next?.value == "/basliklar/kanal/spor?p=3")
        all.add(try page(topic(2, "2026-10-11") + topic(1), 4))
        #expect(all.next == nil)
    }

    @Test func pinnedComeFirstThenTheOthersInTurkishOrder() throws {
        let names = [
            "#zaman", "#üzüm", "#uzay", "#şehir", "#spor", "#öykü", "#oyun", "#istatistik", "#ilişkiler",
            "#ısı", "#hukuk", "#çevre", "#cuma", "#Anket"
        ]
        let listed = try names.enumerated().map { try channel($0.element, "/basliklar/kanal/k\($0.offset)") }
        let order = Channel.ordered(pinned: [], listed: listed)
        #expect(order.pinned.isEmpty)
        #expect(order.others.map(\.name) == [
            "#Anket", "#cuma", "#çevre", "#hukuk", "#ısı", "#ilişkiler", "#istatistik", "#oyun", "#öykü",
            "#spor", "#şehir", "#uzay", "#üzüm", "#zaman"
        ])
    }

    @Test func everyChannelComesOnceAndAGonePinStays() throws {
        let spor = try channel("#spor"), bilim = try channel("#bilim"), gone = try channel("#gitti")
        let renamed = Channel(name: "#sporlar", description: "yeni", path: spor.path)
        let order = Channel.ordered(pinned: [gone, spor, gone], listed: [bilim, renamed, bilim])
        #expect(order.pinned == [gone, renamed])
        #expect(order.others == [bilim])
        let offline = Channel.ordered(pinned: [gone, spor], listed: [])
        #expect(offline.pinned == [gone, spor])
        #expect(offline.others.isEmpty)
    }

    @Test func theSampleChannelsAreTheDesigns() async throws {
        let library = Library(source: SampleSource())
        let channels = try await library.channels()
        #expect(channels == SampleSource.channels)
        let order = Channel.ordered(pinned: [], listed: channels)
        #expect(order.others.map(\.name) == [
            "#bilim", "#edebiyat", "#ilişkiler", "#seyahat", "#siyaset", "#spor", "#teknoloji", "#yemek-içmek"
        ])
        for channel in channels {
            let page = try await library.channelPage(at: channel.path)
            #expect(page.topics.isEmpty == (channel.name == "#seyahat"), "\(channel.name)")
            for summary in page.topics {
                let opened = try await library.topicPage(at: summary.path)
                #expect(opened.title == summary.title)
            }
        }
        let technology = try #require(channels.first { $0.name == "#teknoloji" })
        #expect(try await library.channelPage(at: technology.path).topics.map(\.count) == ["128", "41", "23", "17"])
    }

    @Test func theSampleChannelWithTwoPages() async throws {
        let library = Library(source: SampleSource())
        var all = try await library.channelPage(at: try path("/basliklar/kanal/spor"))
        let next = try #require(all.next)
        #expect(all.topics.count == 5)
        #expect(all.topics.contains { $0.count.isEmpty })
        all.add(try await library.channelPage(at: next))
        #expect(all.topics.count == 7, "One of the three on page 2 was on page 1")
        #expect(all.next == nil)
    }

    @Test func theSampleStatesOfTheChannelPages() async throws {
        let spor = try path("/basliklar/kanal/spor")
        let listFailed = Library(source: SampleSource(state: "list-failed"))
        await #expect(throws: PageError.offline) { try await listFailed.channelPage(at: spor) }
        #expect(try await listFailed.channels().count == 8)
        let channelsFailed = Library(source: SampleSource(state: "channels-failed"))
        await #expect(throws: PageError.offline) { try await channelsFailed.channels() }
        #expect(try await channelsFailed.channelPage(at: spor).topics.count == 5)
        // The states of an open topic leave the channels alone.
        for state in ["failed", "empty"] {
            let library = Library(source: SampleSource(state: state))
            #expect(try await library.channels().count == 8)
            #expect(try await library.channelPage(at: spor).topics.count == 5)
        }
        for (state, address) in [("list-loading", spor), ("channels-loading", Channel.listPath)] {
            let source = SampleSource(state: state)
            let task = Task { try await source.page(at: address) }
            try await Task.sleep(for: .milliseconds(100))
            task.cancel()
            await #expect(throws: CancellationError.self, "\(state)") { try await task.value }
        }
    }
}
