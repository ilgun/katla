import Foundation
import Testing
@testable import Katla

@MainActor
struct SitePathTests {
    @Test func keepsSiteLinks() {
        #expect(SitePath(href: "/konu--12?a=popular")?.value == "/konu--12?a=popular")
        #expect(SitePath(href: "https://eksisozluk.com/entry/1")?.value == "/entry/1")
    }

    @Test(arguments: [
        "https://example.com/", "//example.com/x", "https://eksisozluk.com.example.com/",
        "javascript:alert(1)", "mailto:a@example.com"
    ])
    func rejectsEverythingElse(href: String) {
        #expect(SitePath(href: href) == nil)
    }

    @Test func turnsPagesWithoutLosingFilters() throws {
        let path = try #require(SitePath(href: "/konu--12?a=popular&p=2"))
        #expect(path.page(3).value == "/konu--12?a=popular&p=3")
        #expect(path.isFiltered)
        #expect(path.unfiltered.value == "/konu--12")
    }

    @Test func neverLeavesTheSite() throws {
        let path = try #require(SitePath(href: "https://eksisozluk.com//example.com/x"))
        #expect(path.url.host() == "eksisozluk.com")
        #expect(path.page(2).url.host() == "eksisozluk.com")
        #expect(!path.isReadable)
    }

    @Test func keepsEncodedCharacters() throws {
        let path = try #require(SitePath(href: "/konu--12?a=find&keywords=c%2B%2B"))
        #expect(path.page(2).value == "/konu--12?a=find&keywords=c%2B%2B&p=2")
    }

    @Test func knowsWhichPagesItCanShow() {
        for href in ["/konu--12", "/konu--12?p=3", "/entry/99", "/?q=pena"] {
            #expect(SitePath(href: href)?.isReadable == true, "\(href)")
        }
        for href in ["/", "/img/abc123", "/biri/yazar", "/iletisim", "/basliklar/gundem"] {
            #expect(SitePath(href: href)?.isReadable == false, "\(href)")
        }
    }

    @Test func keepsTurkishSearchTerms() throws {
        let path = try #require(SitePath(href: "/?q=çay+saati"))
        #expect(path.value == "/?q=%C3%A7ay+saati")
        #expect(path.page(2).value == "/?q=%C3%A7ay+saati&p=2")
    }
}
