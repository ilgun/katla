import Foundation
import Testing
@testable import Katla

@MainActor
struct PageParserTests {
    private func source(_ html: String) -> SourcePage {
        SourcePage(path: SitePath(href: "/konu--12")!, html: html)
    }

    @Test func readsTopicsAndSkipsAds() throws {
        let topics = try PageParser.topics(in: SampleSource.feed)
        try #require(topics.count == 24)
        #expect(topics[2].title == "formula 1")
        #expect(topics[2].count == "2,1b")
        #expect(topics[0].path.value == "/ornek-baslik--1?a=popular")
        #expect(!topics.contains { $0.title.contains("reklam") })
    }

    @Test func readsDebe() throws {
        let html = #"<ul class="topic-list partial"><li><a href="/entry/9"><span class="caption">bir başlık</span></a></li></ul>"#
        let topic = try #require(try PageParser.topics(in: html).first)
        #expect(topic.title == "bir başlık")
        #expect(topic.count.isEmpty)
    }

    @Test func readsEntries() throws {
        let page = try PageParser.topicPage(in: source(SampleSource.topic))
        #expect(page.path.value == "/konu--12")
        #expect(page.title == "katlanan telefonla kitap okumak")
        #expect(page.number == 2)
        #expect(page.count == 13)
        #expect(page.entries.map(\.id) == ["101", "102", "103", "104", "105", "106"])
        try #require(page.entries.count == 6)
        #expect(page.entries[0].author == "ornek yazar")
        #expect(page.entries[0].favorites == 42)
        #expect(page.entries[1].date == "25.12.2026 09:31 ~ 09:40")
    }

    @Test func rendersTextBreaksAndLinks() throws {
        let body = try #require(try PageParser.topicPage(in: source(SampleSource.topic)).entries.first?.body)
        let text = String(body.characters)
        #expect(text.hasPrefix("açınca iki sayfa"))
        #expect(text.hasSuffix("hissediyor.\n\n(bkz: cep kitabı)"))
        #expect(!text.contains("  "))
        #expect(body.runs.compactMap(\.link).map(\.absoluteString) == ["https://eksisozluk.com/?q=cep+kitab%C4%B1"])
    }

    @Test func dropsUnsafeLinks() throws {
        let html = """
        <h1 id="title" data-title="t"></h1><ul id="entry-item-list"><li data-id="1">
        <div class="content"><a href="javascript:alert(1)">tıkla</a><script>x()</script></div></li></ul>
        """
        let body = try #require(try PageParser.topicPage(in: source(html)).entries.first?.body)
        #expect(String(body.characters) == "tıkla")
        #expect(body.runs.allSatisfy { $0.link == nil })
    }

    @Test func reportsUnknownPages() {
        #expect(throws: PageError.unexpectedPage) { try PageParser.topics(in: "<p>merhaba</p>") }
        #expect(throws: PageError.unexpectedPage) { try PageParser.topicPage(in: source("")) }
    }
}
