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

    @Test func keepsTurkishSearchTerms() throws {
        let path = try #require(SitePath(href: "/?q=çay+saati"))
        #expect(path.value == "/?q=%C3%A7ay+saati")
        #expect(path.page(2).value == "/?q=%C3%A7ay+saati&p=2")
    }
}
